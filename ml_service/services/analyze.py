"""Orchestrates the full analyze pipeline: classify -> segment -> plate-detect
-> portion lookup -> nutrition calculation. See CLAUDE.md's Weight/Calorie
Estimation section for the pipeline this implements.
"""

from fastapi import HTTPException
from PIL import Image

from config.reference_data import REFERENCE_DATA, calculate_nutrition, get_portion_grams
from services.inference import predict_dish, predict_mask
from services.plate_detection import detect_plate, plate_mask

# The retrained classifier has an "other" class for out-of-scope *food*,
# but still no "not food at all" class — it never abstains on a photo with
# no food in it. The segmentation model's mask coverage is a much better
# signal for that case:
# spot-checked against 4 genuinely non-food images (app UI screenshots) and
# 5 real food photos (in-scope and out-of-scope dishes alike) — coverage
# was exactly 0.00% every time for the non-food images and 13-38% every
# time for real food. Not validated against a large/diverse dataset yet
# (same pending-tuning caveat as this project's other heuristic
# thresholds), but the separation was clean enough to act on.
NOT_FOOD_MASK_COVERAGE_THRESHOLD = 0.03

# The retrained classifier's catch-all label — food, but not one of the 10
# supported dishes. No reference_data.py entry, so no weight/nutrition can
# be estimated; the /analyze response for this case is just a message.
OTHER_DISH_KEY = "other"

# Even when the model DOES pick a specific dish, it's sometimes confidently
# wrong on an out-of-scope photo (observed in testing: haleem -> biryani,
# etc. — it picks a real class instead of "other"). A sub-threshold
# confidence is the only partial signal for that, so we surface it as a
# `low_confidence` flag for the app to warn on. 0.65 (65%) is a starting
# value — same pending-tuning caveat as this project's other heuristic
# thresholds; adjust if testing finds a better cut-off.
LOW_CONFIDENCE_THRESHOLD = 0.65


def analyze_image(image: Image.Image) -> dict:
    dish_key, confidence = predict_dish(image)
    mask = predict_mask(image)  # 256x256 binary, food=1

    food_pixel_coverage = mask.sum() / mask.size
    if food_pixel_coverage < NOT_FOOD_MASK_COVERAGE_THRESHOLD:
        raise HTTPException(
            status_code=422,
            detail="No food detected in this photo. Please take a clear photo of a plate of food.",
        )

    if dish_key == OTHER_DISH_KEY:
        # Recognised as food, but not a supported dish. Skip the entire
        # weight/portion/nutrition pipeline — there's nothing to base it on
        # — and return just an explanatory message. No weight_grams /
        # calories / macros keys in this branch.
        return {
            "dish": "other",
            "is_recognized": False,
            "message": (
                "Yeh khana humari supported 10 dishes mein se nahi hai. "
                "Weight/calories estimate nahi ki ja sakti. Aap 'Edit' button se "
                "manually koi supported-dish select kar sakte hain agar yeh unmein se "
                "milti-julti ho."
            ),
        }

    plate = detect_plate(image, size=mask.shape[0])

    if plate is not None:
        # Plate-relative ratio: food pixels within the detected plate
        # ellipse, divided by the ellipse's own area. Excludes table/
        # background clutter that the whole-image ratio would otherwise
        # include. The denominator uses plate["area"] — the closed-form
        # ellipse area (pi * semi-major * semi-minor) from
        # plate_detection.py — rather than counting the rasterized mask's
        # pixels, since that's exact for the fitted ellipse instead of
        # subject to rasterization rounding at its boundary. The numerator
        # still needs the rasterized mask, since it's intersected
        # pixel-by-pixel against the food segmentation mask.
        p_mask = plate_mask(plate)
        food_pixels = int((mask & p_mask).sum())
        plate_pixels = plate["area"]
        area_ratio = food_pixels / plate_pixels if plate_pixels > 0 else 0.0
        method_used = "plate_calibrated"
    else:
        food_pixels = int(mask.sum())
        total_pixels = int(mask.size)
        area_ratio = food_pixels / total_pixels if total_pixels > 0 else 0.0
        method_used = "estimated"

    category = get_portion_grams(dish_key, area_ratio)
    weight_grams = REFERENCE_DATA[dish_key]["portions_g"][category]
    nutrition = calculate_nutrition(dish_key, weight_grams)

    result = {
        "dish": dish_key,
        "is_recognized": True,
        "weight_grams": weight_grams,
        "calories": nutrition["calories"],
        "carbs": nutrition["carbs"],
        "protein": nutrition["protein"],
        "fats": nutrition["fats"],
        "method_used": method_used,
        "source": REFERENCE_DATA[dish_key]["source"],
        "confidence": round(confidence * 100, 1),  # 0-100 scale
        # Exposed for the Node backend to persist alongside each meal log
        # (accuracy analysis in the FYP report) — these were already
        # computed above, just not returned before.
        "portion_size": category,  # "small" | "medium" | "large"
        "food_ratio": round(area_ratio, 4),
        "plate_detected": plate is not None,
    }

    # A specific dish was picked, but not confidently — the app shows a
    # "this might be wrong, tap Edit" warning without discarding the result.
    if confidence < LOW_CONFIDENCE_THRESHOLD:
        result["low_confidence"] = True

    return result
