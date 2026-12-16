"""Writes backend/data/portionUnits.json (used by NutriBot to log meals) from
reference_data.py. Run again whenever the dish data changes."""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "ml_service"))
from config.reference_data import PLATE_IN_KATORI, REFERENCE_DATA  # noqa: E402

OUT = ROOT / "backend" / "data" / "portionUnits.json"


def build():
    dishes = {
        key: {"portionType": d["portion_type"], "unitsG": d["units_g"], "per100g": d["per_100g"]}
        for key, d in sorted(REFERENCE_DATA.items())
        if "portion_type" in d and "units_g" in d
    }
    return {"plateInKatori": PLATE_IN_KATORI, "dishes": dishes}


if __name__ == "__main__":
    OUT.write_text(json.dumps(build(), indent=1) + "\n", encoding="utf-8")
    print(len(build()["dishes"]), "dishes ->", OUT)
