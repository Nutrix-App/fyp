"""Orchestrates the full analyze pipeline: classify -> segment -> plate-detect
-> portion lookup -> nutrition calculation. See CLAUDE.md's Weight/Calorie
Estimation section for the pipeline this implements.
"""

from fastapi import HTTPException
from PIL import Image

from config.reference_data import REFERENCE_DATA, calculate_nutrition, get_portion_grams
from services.inference import predict_dish, predict_mask
from services.plate_detection import detect_plate, plate_mask

# predict_dish() has no "not food" class — it always force-picks one of its
# 10 known dishes, even for a photo with no food in it at all. The
# segmentation model's mask coverage is a much better signal for that case:
# spot-checked against 4 genuinely non-food images (app UI screenshots) and
# 5 real food photos (in-scope and out-of-scope dishes alike) — coverage
# was exactly 0.00% every time for the non-food images and 13-38% every
# time for real food. Not validated against a large/diverse dataset yet
# (same pending-tuning caveat as this project's other heuristic
# thresholds), but the separation was clean enough to act on.
NOT_FOOD_MASK_COVERAGE_THRESHOLD = 0.03


def analyze_image(image: Image.Image) -> dict:
    dish_key, confidence = predict_dish(image)
    mask = predict_mask(image)  # 256x256 binary, food=1

    food_pixel_coverage = mask.sum() / mask.size
    if food_pixel_coverage < NOT_FOOD_MASK_COVERAGE_THRESHOLD:
        raise HTTPException(
            status_code=422,
            detail="No food detected in this photo. Please take a clear photo of a plate of food.",
        )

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

    return {
        "dish": dish_key,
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
