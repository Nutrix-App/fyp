"""Portion logic (Part C2): per-dish tier from coverage, suggestion per
portion_type, grams per answer, and PLATE_IN_KATORI used everywhere."""

import pytest

import config.reference_data as rd
from config.reference_data import (
    PLATE_IN_KATORI,
    PORTION_AMOUNT_BY_TIER,
    REFERENCE_DATA,
    get_portion_tier,
    grams_for_portion,
    suggest_portion,
)

DISHES = [key for key, entry in REFERENCE_DATA.items() if "coverage" in entry]


def test_46_current_dishes():
    assert len(DISHES) == 46


# --- tier from coverage ------------------------------------------------------


@pytest.mark.parametrize("dish", DISHES)
def test_tier_uses_the_dish_own_cut_offs(dish):
    cuts = REFERENCE_DATA[dish]["coverage"]
    below, above = cuts["small_below"], cuts["large_above"]
    assert get_portion_tier(dish, below - 0.001) == "small"
    assert get_portion_tier(dish, below) == "medium"  # boundaries are medium
    assert get_portion_tier(dish, cuts["typical"]) == "medium"
    assert get_portion_tier(dish, above) == "medium"
    assert get_portion_tier(dish, above + 0.001) == "large"


def test_same_coverage_gives_different_tiers_for_different_dishes():
    # 0.20: small for haleem (< 0.24), medium for nihari (0.20-0.40),
    # large for kulfi (> 0.17).
    assert get_portion_tier("haleem", 0.20) == "small"
    assert get_portion_tier("nihari", 0.20) == "medium"
    assert get_portion_tier("kulfi", 0.20) == "large"


# --- suggestion per portion_type ---------------------------------------------


@pytest.mark.parametrize(
    ("dish", "tier", "expected"),
    [
        ("gulab_jamun", "small", {"pieces": 1}),
        ("gulab_jamun", "medium", {"pieces": 1}),
        ("gulab_jamun", "large", {"pieces": 2}),
        ("hari_chutney", "small", {"chamach": 1}),
        ("hari_chutney", "large", {"chamach": 2}),
        ("nihari", "small", {"container": "katori", "amount": 0.5}),
        ("nihari", "medium", {"container": "katori", "amount": 1}),
        ("nihari", "large", {"container": "katori", "amount": 1.5}),
        ("pulao", "small", {"container": "plate", "amount": 0.25}),
        ("pulao", "medium", {"container": "plate", "amount": 0.5}),
        ("pulao", "large", {"container": "plate", "amount": 0.75}),
    ],
)
def test_suggestion_by_portion_type(dish, tier, expected):
    assert suggest_portion(dish, tier) == expected


def test_a_container_override_for_katori_dishes():
    assert suggest_portion("nihari", "medium", container="plate") == {
        "container": "plate",
        "amount": 0.5,
    }
    assert suggest_portion("biryani", "large", container="katori") == {
        "container": "katori",
        "amount": 1.5,
    }


def test_default_containers():
    plate_dishes = {k for k in DISHES if REFERENCE_DATA[k]["default_container"] == "plate"}
    assert plate_dishes == {"biryani", "pulao", "fried_rice", "mutanjan"}
    for key in DISHES:
        entry = REFERENCE_DATA[key]
        if entry["portion_type"] == "katori":
            assert entry["default_container"] in ("katori", "plate")
        else:
            assert entry["default_container"] is None


# --- grams per answer --------------------------------------------------------


@pytest.mark.parametrize(
    ("dish", "portion", "grams"),
    [
        ("nihari", {"container": "katori", "amount": 1}, 240.0),
        ("nihari", {"container": "plate", "amount": 0.5}, 240.0),
        ("nihari", {"container": "plate", "amount": 1}, 480.0),  # poori plate
        ("boiled_egg", {"pieces": 2}, 100.0),
        ("hari_chutney", {"chamach": 2}, 30.0),
        ("gulab_jamun", {"pieces": 1.5}, 67.5),
    ],
)
def test_grams_for_each_portion_type(dish, portion, grams):
    assert grams_for_portion(dish, portion) == grams


@pytest.mark.parametrize("dish", [k for k in DISHES if REFERENCE_DATA[k]["portion_type"] == "katori"])
def test_plate_is_plate_in_katori_times_katori_for_every_katori_dish(dish):
    units = REFERENCE_DATA[dish]["units_g"]
    assert units["plate"] == units["katori"] * PLATE_IN_KATORI
    assert grams_for_portion(dish, {"container": "plate", "amount": 1}) == round(
        units["katori"] * PLATE_IN_KATORI, 1
    )


def test_plate_in_katori_is_the_single_source(monkeypatch):
    # Changing the one constant changes plate grams; no other copy of "2".
    monkeypatch.setattr(rd, "PLATE_IN_KATORI", 3)
    assert grams_for_portion("nihari", {"container": "plate", "amount": 1}) == 720.0


def test_tier_amount_table():
    assert PORTION_AMOUNT_BY_TIER == {
        "pieces": {"small": 1, "medium": 1, "large": 2},
        "chamach": {"small": 1, "medium": 1, "large": 2},
        "katori": {"small": 0.5, "medium": 1, "large": 1.5},
        "plate": {"small": 0.25, "medium": 0.5, "large": 0.75},
    }
