"""REFERENCE_DATA must equal NutriX_Dish_Data_Final.csv exactly.

The CSV is not committed to the repo; it lives in the project root. The
test skips when the CSV is not there.
"""

import csv
from pathlib import Path

import pytest

from config.reference_data import REFERENCE_DATA

CSV_PATH = Path(__file__).resolve().parents[2] / "NutriX_Dish_Data_Final.csv"

UNIT_COLUMNS = {
    "piece": "grams_per_piece",
    "katori": "grams_per_katori",
    "plate": "grams_per_plate",
    "chamach": "grams_per_chamach",
}


def _dish_rows():
    if not CSV_PATH.exists():
        pytest.skip(f"{CSV_PATH.name} not found in the project root")
    with CSV_PATH.open(encoding="utf-8-sig", newline="") as f:
        return [row for row in csv.DictReader(f) if row["key"] != "other"]


def test_every_csv_dish_has_an_entry():
    rows = _dish_rows()
    assert len(rows) == 46
    missing = [row["key"] for row in rows if row["key"] not in REFERENCE_DATA]
    assert missing == []


def test_no_extra_entries_besides_legacy_mutton_chops():
    keys = {row["key"] for row in _dish_rows()}
    assert set(REFERENCE_DATA) - keys == {"mutton_chops"}


def test_every_number_matches_the_csv():
    for row in _dish_rows():
        entry = REFERENCE_DATA[row["key"]]
        key = row["key"]

        assert entry["per_100g"] == {
            "calories": float(row["kcal_100g"]),
            "carbs": float(row["carbs_100g"]),
            "protein": float(row["protein_100g"]),
            "fats": float(row["fat_100g"]),
        }, key

        expected_units = {
            unit: float(row[col]) for unit, col in UNIT_COLUMNS.items() if row[col].strip()
        }
        assert entry["units_g"] == expected_units, key

        assert entry["coverage"] == {
            "small_below": float(row["coverage_small_below"]),
            "typical": float(row["coverage_typical"]),
            "large_above": float(row["coverage_large_above"]),
        }, key

        assert entry["portion_type"] == row["portion_type"], key
        assert entry["default_container"] == (row["default_container"] or None), key
        assert entry["source"] == row["source"], key
        assert entry["source_link"] == row["source_link"], key


def test_medium_portion_follows_the_portion_type():
    for row in _dish_rows():
        entry = REFERENCE_DATA[row["key"]]
        units = entry["units_g"]
        if row["portion_type"] == "pieces":
            expected = units["piece"]
        elif row["portion_type"] == "chamach":
            expected = units["chamach"]
        elif row["default_container"] == "plate":
            expected = units["plate"] * 0.5
        else:
            expected = units["katori"]

        portions = entry["portions_g"]
        assert portions["medium"] == expected, row["key"]
        assert portions["small"] == round(expected * 0.5, 1), row["key"]
        assert portions["large"] == round(expected * 1.5, 1), row["key"]


def test_legacy_mutton_chops_unchanged():
    assert REFERENCE_DATA["mutton_chops"] == {
        "portions_g": {"small": 75, "medium": 150, "large": 225},
        "per_100g": {"calories": 280, "carbs": 3, "protein": 25, "fats": 19},
        "source": "secondary_estimate",
    }
