"""Unit tests for analyze_image() with the models mocked out.

predict_dish_with_top3 (what analyze.py calls; predict_dish is a thin
wrapper around it), predict_mask and detect_plate are replaced, so these
tests never load a model and run in milliseconds.
"""

import math

import numpy as np
import pytest
from fastapi import HTTPException
from PIL import Image

from config.reference_data import PLATE_IN_KATORI, REFERENCE_DATA
from services import analyze

IMAGE = Image.new("RGB", (64, 64))

# Every key a recognized-dish response had before the 47-class change.
OLD_KEYS = {
    "dish",
    "is_recognized",
    "weight_grams",
    "calories",
    "carbs",
    "protein",
    "fats",
    "method_used",
    "source",
    "confidence",
    "portion_size",
    "food_ratio",
    "plate_detected",
}
NEW_KEYS = {"portion_type", "portion_suggestion", "portion_units"}

# A subset of the checkpoint's show_two_names_pairs (raw class names).
PAIRS = [("biryani", "pulao"), ("nihari", "paye"), ("alo mutter", "aloo gobi")]


def mask_with_coverage(coverage: float) -> np.ndarray:
    """256x256 uint8 mask whose food coverage is `coverage` (rounded to whole
    rows)."""
    mask = np.zeros((256, 256), dtype=np.uint8)
    mask[: round(256 * coverage), :] = 1
    return mask


@pytest.fixture
def run(monkeypatch):
    """run(top3, coverage, plate=None) -> analyze_image() result.

    top3 is [(key, prob), ...]; the first entry is the prediction unless
    `dish` / `confidence` are given (e.g. "other" from low confidence).
    """
    monkeypatch.setattr(analyze, "_lookalike_pairs", None)
    monkeypatch.setattr(
        analyze, "get_classifier_settings", lambda: {"show_two_names_pairs": PAIRS}
    )

    def _run(top3, coverage, dish=None, confidence=None, plate=None):
        dish = dish if dish is not None else top3[0][0]
        confidence = confidence if confidence is not None else top3[0][1]
        monkeypatch.setattr(
            analyze, "predict_dish_with_top3", lambda image: (dish, confidence, top3)
        )
        monkeypatch.setattr(analyze, "predict_mask", lambda image: mask_with_coverage(coverage))
        monkeypatch.setattr(analyze, "detect_plate", lambda image, size=256: plate)
        return analyze.analyze_image(IMAGE)

    return _run


# --- not-food gate and Rule A ---------------------------------------------


def test_gate_rejects_a_near_empty_mask_with_422(run):
    with pytest.raises(HTTPException) as exc:
        run([("biryani", 0.60), ("pulao", 0.30), ("fried_rice", 0.05)], coverage=0.01)
    assert exc.value.status_code == 422
    assert "No food detected" in exc.value.detail


def test_rule_a_trusts_a_sure_classifier_and_flags_mask_uncertain(run):
    result = run([("kulfi", 0.97), ("phirni", 0.02), ("rasgulla", 0.01)], coverage=0.01)
    assert result["dish"] == "kulfi"
    assert result["mask_uncertain"] is True
    assert result["method_used"] == "classifier_only"
    assert result["portion_size"] == "medium"
    assert result["portion_suggestion"] == {"pieces": 1}
    assert result["weight_grams"] == 45.0  # 1 kulfi
    assert result["plate_detected"] is False


def test_confidence_094_with_an_empty_mask_is_still_422(run):
    with pytest.raises(HTTPException) as exc:
        run([("gulab_jamun", 0.94), ("rasgulla", 0.04), ("kulfi", 0.01)], coverage=0.0)
    assert exc.value.status_code == 422


def test_rule_a_never_rescues_other(run):
    with pytest.raises(HTTPException):
        run([("other", 0.99), ("kulfi", 0.005), ("phirni", 0.003)], coverage=0.0)


# --- "other" -----------------------------------------------------------------


def test_others_class_returns_the_message_branch_without_suggestions(run):
    result = run([("other", 0.91), ("haleem", 0.05), ("daal_mash", 0.02)], coverage=0.40)
    assert result == {
        "dish": "other",
        "is_recognized": False,
        "message": analyze.OTHER_MESSAGE,
    }
    assert "supported 46 dishes" in result["message"]


def test_low_confidence_becomes_other_with_suggestions(run):
    # The model's top-1 is a real dish, but below the 0.82 threshold, so the
    # prediction is "other" — offer the likely dishes (prob >= 0.10).
    result = run(
        [("biryani", 0.55), ("pulao", 0.30), ("fried_rice", 0.08)],
        coverage=0.40,
        dish="other",
        confidence=0.55,
    )
    assert result["dish"] == "other"
    assert result["is_recognized"] is False
    assert result["suggestions"] == ["biryani", "pulao"]  # fried_rice < 0.10
    assert "weight_grams" not in result


# --- look-alike pairs --------------------------------------------------------


def test_a_lookalike_pair_sets_low_confidence_and_alternative_dish(run):
    result = run([("biryani", 0.85), ("pulao", 0.12), ("fried_rice", 0.02)], coverage=0.33)
    assert result["low_confidence"] is True
    assert result["alternative_dish"] == "pulao"


def test_raw_class_names_in_pairs_are_mapped_to_keys(run):
    # ("alo mutter", "aloo gobi") in the checkpoint -> aloo_mutter / aloo_gobi.
    result = run([("aloo_gobi", 0.86), ("aloo_mutter", 0.11), ("bhindi", 0.01)], coverage=0.40)
    assert result["alternative_dish"] == "aloo_mutter"


def test_a_pair_runner_up_below_010_is_not_flagged(run):
    result = run([("biryani", 0.93), ("pulao", 0.05), ("fried_rice", 0.01)], coverage=0.33)
    assert "low_confidence" not in result
    assert "alternative_dish" not in result


def test_a_runner_up_that_is_not_a_pair_is_not_flagged(run):
    result = run([("biryani", 0.85), ("haleem", 0.12), ("pulao", 0.02)], coverage=0.33)
    assert "alternative_dish" not in result


# --- a normal dish -----------------------------------------------------------


def test_a_normal_dish_keeps_every_old_key_and_adds_the_portion_keys(run):
    result = run([("nihari", 0.97), ("paye", 0.02), ("haleem", 0.01)], coverage=0.30)
    assert set(result) == OLD_KEYS | NEW_KEYS
    assert result["is_recognized"] is True
    assert result["method_used"] == "photo_suggested"
    assert result["confidence"] == 97.0
    assert result["source"] == REFERENCE_DATA["nihari"]["source"]


def test_a_normal_dish_portion_comes_from_coverage_not_the_plate(run):
    # nihari cut-offs: small < 0.20, large > 0.40. Coverage 0.30 -> medium,
    # whether or not a plate is found.
    plate = {
        "center": (128.0, 128.0),
        "axes": (60.0, 60.0),
        "angle": 0.0,
        "area": math.pi * 60 * 60,
        "size": 256,
    }
    with_plate = run([("nihari", 0.97), ("paye", 0.02), ("haleem", 0.01)], coverage=0.30, plate=plate)
    without = run([("nihari", 0.97), ("paye", 0.02), ("haleem", 0.01)], coverage=0.30)

    for result in (with_plate, without):
        assert result["portion_size"] == "medium"
        assert result["portion_type"] == "katori"
        assert result["portion_suggestion"] == {"container": "katori", "amount": 1}
        assert result["weight_grams"] == 240.0
        assert result["calories"] == round(172.07 * 2.4, 1)
        assert result["portion_units"] == {"katori": 240.0, "plate": 240.0 * PLATE_IN_KATORI}
    assert with_plate["plate_detected"] is True
    assert without["plate_detected"] is False
    assert with_plate["food_ratio"] != without["food_ratio"]  # plate ratio still reported


@pytest.mark.parametrize(
    ("coverage", "tier", "suggestion", "grams"),
    [
        (0.20, "small", {"container": "plate", "amount": 0.25}, 98.0),
        (0.33, "medium", {"container": "plate", "amount": 0.5}, 196.0),
        (0.50, "large", {"container": "plate", "amount": 0.75}, 294.0),
    ],
)
def test_biryani_tiers_use_its_default_plate(run, coverage, tier, suggestion, grams):
    # biryani cut-offs: small < 0.25, large > 0.46; default container plate.
    result = run([("biryani", 0.97), ("fried_rice", 0.02), ("haleem", 0.01)], coverage=coverage)
    assert result["portion_size"] == tier
    assert result["portion_suggestion"] == suggestion
    assert result["weight_grams"] == grams
