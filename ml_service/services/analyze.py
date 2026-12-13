"""Orchestrates the full analyze pipeline: classify -> segment -> plate-detect
-> portion suggestion -> nutrition calculation. See CLAUDE.md's Weight/Calorie
Estimation section for the pipeline this implements.
"""

from fastapi import HTTPException
from PIL import Image

from config.class_mapping import CLASS_NAME_MAPPING
from config.reference_data import (
    REFERENCE_DATA,
    calculate_nutrition,
    get_portion_tier,
    grams_for_portion,
    suggest_portion,
)
from services.inference import predict_dish_with_top3, predict_mask
from services.model_loader import get_classifier_settings
from services.plate_detection import detect_plate, plate_mask

# Not-food gate on the U-Net v2 mask (whole-image food coverage). The
# classifier has an "others" class for out-of-scope *food*, but no "not
# food at all" class, so the mask decides that case.
# Measured with the v2 U-Net and the 47-class classifier together, exact
# runtime preprocessing, on 2,594 photos:
#   - v2 test split: 1,434 food + 15 not-food. Gate rejected 10 food; all 15
#     not-food rejected.
#   - eval_only: 551 food look-alikes. Gate rejected 1.
#   - cut.rar: 528 food + 20 not-food. Gate rejected 3 food; 1 not-food
#     (cutlery, 5.1% mask) passed the gate, but the classifier said "other".
#   - 10 synthetic images (white, black, grey, noise, 2 empty plates, menu
#     text, flat colours): all rejected.
# Real photos of the 46 dishes: 1,746, of which the gate rejected only 3
# (fried_egg, kulfi, boiled_Egg: all white foods, rescued by Rule A below
# when the classifier is sure). Not-food photos that got a dish name and
# calories: 0 of 45.
NOT_FOOD_MASK_COVERAGE_THRESHOLD = 0.03

# Rule A (mask override): when the gate would reject but the classifier
# names a supported dish with confidence >= 0.95, trust the classifier and
# return a medium portion flagged `mask_uncertain`, instead of a 422.
# Why 0.95: it rescued 2 real dish photos and let 0 not-food through. At
# 0.80-0.90 an empty plate passed as gulab_jamun (0.949).
#
# Rule B (weak mask + low confidence -> reject) is deliberately NOT used.
# At every value tested (coverage 0.05 / 0.07 / 0.10) it rejected real dish
# photos (1 / 3 / 4) and caught at most 1 not-food photo, so it fails the
# U-Net README's own acceptance rule (drop the rule in that case).
MASK_OVERRIDE_CONFIDENCE = 0.95

# The classifier's catch-all — food, but not one of the 46 supported
# dishes (or not confident enough to name one). No reference_data.py entry,
# so no weight/nutrition can be estimated; the response is a message.
OTHER_DISH_KEY = "other"

# A named dish whose runner-up is a known look-alike (the checkpoint's
# show_two_names_pairs, e.g. biryani/pulao, nihari/paye) gets
# `low_confidence: True` and `alternative_dish` when the runner-up has at
# least this probability. (The old LOW_CONFIDENCE_THRESHOLD = 0.65 is gone:
# with this model anything below the checkpoint's 0.82 threshold is
# already "other".)
PAIR_SECOND_MIN_PROB = 0.10

# For an "other" result caused by low confidence (not by the "others"
# class), dishes with at least this probability are offered first in the
# manual picker as `suggestions` (up to 3).
SUGGESTION_MIN_PROB = 0.10
MAX_SUGGESTIONS = 3

OTHER_MESSAGE = (
    "Yeh khana humari supported 46 dishes mein se nahi hai. "
    "Weight/calories estimate nahi ki ja sakti. Aap 'Edit' button se "
    "manually koi supported-dish select kar sakte hain agar yeh unmein se "
    "milti-julti ho."
)

_lookalike_pairs = None


def _lookalike_key_pairs() -> set:
    """show_two_names_pairs from the checkpoint, as unordered pairs of
    reference_data.py keys."""
    global _lookalike_pairs
    if _lookalike_pairs is None:
        _lookalike_pairs = {
            frozenset(CLASS_NAME_MAPPING.get(name, name) for name in pair)
            for pair in get_classifier_settings()["show_two_names_pairs"]
        }
    return _lookalike_pairs


def _is_supported(dish_key: str) -> bool:
    return dish_key != OTHER_DISH_KEY and dish_key in REFERENCE_DATA


def _dish_result(dish_key, confidence, tier, method_used, food_ratio, plate_detected):
    # The photo only suggests a portion; the app asks the user to confirm
    # it (and can recompute grams from portion_units when they change it).
    suggestion = suggest_portion(dish_key, tier)
    weight_grams = grams_for_portion(dish_key, suggestion)
    nutrition = calculate_nutrition(dish_key, weight_grams)
    return {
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
        # (accuracy analysis in the FYP report).
        "portion_size": tier,  # "small" | "medium" | "large"
        "food_ratio": round(food_ratio, 4),
        "plate_detected": plate_detected,
        "portion_type": REFERENCE_DATA[dish_key]["portion_type"],
        "portion_suggestion": suggestion,
        "portion_units": REFERENCE_DATA[dish_key]["units_g"],
    }


def analyze_image(image: Image.Image) -> dict:
    dish_key, confidence, top3 = predict_dish_with_top3(image)
    mask = predict_mask(image)  # 256x256 binary, food=1

    food_pixel_coverage = float(mask.sum() / mask.size)
    if food_pixel_coverage < NOT_FOOD_MASK_COVERAGE_THRESHOLD:
        if _is_supported(dish_key) and confidence >= MASK_OVERRIDE_CONFIDENCE:
            # Rule A: the mask missed the food (typically white foods), but
            # the classifier is sure. No plate/area maths — the mask can't
            # support it — just the dish's medium portion suggestion.
            result = _dish_result(
                dish_key,
                confidence,
                tier="medium",
                method_used="classifier_only",
                food_ratio=food_pixel_coverage,
                plate_detected=False,
            )
            result["mask_uncertain"] = True
            return result
        raise HTTPException(
            status_code=422,
            detail="No food detected in this photo. Please take a clear photo of a plate of food.",
        )

    if dish_key == OTHER_DISH_KEY:
        # Recognised as food, but not a supported dish. Skip the entire
        # weight/portion/nutrition pipeline — there's nothing to base it on
        # — and return just an explanatory message. No weight_grams /
        # calories / macros keys in this branch.
        result = {
            "dish": OTHER_DISH_KEY,
            "is_recognized": False,
            "message": OTHER_MESSAGE,
        }
        # "other" because the model was unsure (its top-1 is a real dish),
        # not because it said "others": offer the likely dishes first.
        if top3[0][0] != OTHER_DISH_KEY:
            suggestions = [
                key for key, prob in top3 if _is_supported(key) and prob >= SUGGESTION_MIN_PROB
            ][:MAX_SUGGESTIONS]
            if suggestions:
                result["suggestions"] = suggestions
        return result

    # The portion suggestion comes from the whole-image coverage against the
    # dish's own cut-offs. The plate detector says "plate found" on 97% of
    # photos, including close-ups with no visible plate, so its ellipse is
    # not trusted for the portion any more. It still runs, and
    # plate_detected / food_ratio are still returned, for the report.
    tier = get_portion_tier(dish_key, food_pixel_coverage)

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
    else:
        food_pixels = int(mask.sum())
        total_pixels = int(mask.size)
        area_ratio = food_pixels / total_pixels if total_pixels > 0 else 0.0

    result = _dish_result(
        dish_key,
        confidence,
        tier=tier,
        method_used="photo_suggested",
        food_ratio=area_ratio,
        plate_detected=plate is not None,
    )

    # Named dish, but the runner-up is a known look-alike with a real
    # chance: warn, and let the Edit screen offer the runner-up first.
    second_key, second_prob = top3[1]
    if (
        frozenset((dish_key, second_key)) in _lookalike_key_pairs()
        and second_prob >= PAIR_SECOND_MIN_PROB
    ):
        result["low_confidence"] = True
        result["alternative_dish"] = second_key

    return result
