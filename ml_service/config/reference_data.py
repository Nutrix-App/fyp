"""
NutriX — Reference Nutrition Data
===================================
Per-100g calorie/macro values aur portion-size (grams) estimates for each
of the 10 supported dishes.

SOURCING NOTE (important — keep this comment, reference in FYP report):
- chicken_wings aur chicken_roast: USDA FoodData Central se direct values
  (meat + skin, roasted, cooked) — via FatSecret/Recipal citing USDA as source.
  Yeh PRIMARY/authoritative data hai.
- Baaki 8 dishes (composite Pakistani curries/sweets): USDA database mein
  yeh specific dishes exist nahi karte (sirf raw ingredients hote hain USDA
  mein). Inke liye established nutrition-tracking platforms (SnapCalorie,
  Clearcals, TarlaDalal) se average/typical serving values li gayi hain —
  yeh SECONDARY estimates hain, USDA jitni authoritative nahi, lekin
  reasonable/defensible hain.

Portion-tier methodology (small/medium/large):
- The "medium" gram value per dish is treated as the AUTHORITATIVE
  standard serving (unchanged — sourced as described above).
- "small" and "large" are NOT hand-estimated any more. They are derived
  from the standard serving using the Swedish Food Agency (Livsmedelsverket)
  portion-size approach — Small = 50% and Large = 150% of the standard
  serving (the 50% / 100% / 150% tier scheme). This same 0.5x / 1.0x / 1.5x
  scheme is used in a 2024 peer-reviewed food-portion / nutrition-estimation
  study, so these tiers are research-backed rather than arbitrary.
      small = round(medium * 0.5)
      large = round(medium * 1.5)
- Applies to all 10 supported dishes. "other" has no REFERENCE_DATA entry
  (generic catch-all, no nutrition data), so no tiers there.

FYP report: cite the Swedish Food Agency portion methodology + the 2024
study for the 50/100/150 tiering.
"""


def _tiers(medium: int) -> dict:
    """Small/Medium/Large grams from the standard (medium) serving, per the
    Swedish Food Agency 50% / 100% / 150% portion scheme."""
    return {
        "small": round(medium * 0.5),
        "medium": medium,
        "large": round(medium * 1.5),
    }


REFERENCE_DATA = {
    "biryani": {
        "portions_g": _tiers(300),
        "per_100g": {"calories": 165, "carbs": 20, "protein": 9, "fats": 6},
        "source": "secondary_estimate",
    },
    "aloo_gobi": {
        "portions_g": _tiers(175),
        "per_100g": {"calories": 125, "carbs": 15, "protein": 3, "fats": 6},
        "source": "secondary_estimate",
    },
    "aloo_mutter": {
        "portions_g": _tiers(175),
        "per_100g": {"calories": 110, "carbs": 13, "protein": 4, "fats": 5},
        "source": "secondary_estimate",
    },
    "bhindi": {
        "portions_g": _tiers(150),
        "per_100g": {"calories": 130, "carbs": 10, "protein": 3, "fats": 8},
        "source": "secondary_estimate",
    },
    "gulab_jamun": {
        "portions_g": _tiers(65),
        "per_100g": {"calories": 320, "carbs": 45, "protein": 4, "fats": 14},
        "source": "secondary_estimate",
    },
    "gajar_ka_halwa": {
        "portions_g": _tiers(100),
        "per_100g": {"calories": 270, "carbs": 28, "protein": 4, "fats": 16},
        "source": "secondary_estimate",
    },
    "bhutta": {
        "portions_g": _tiers(150),
        "per_100g": {"calories": 100, "carbs": 21, "protein": 3, "fats": 1},
        "source": "secondary_estimate",
    },
    "mutton_chops": {
        "portions_g": _tiers(150),
        "per_100g": {"calories": 280, "carbs": 3, "protein": 25, "fats": 19},
        "source": "secondary_estimate",
    },
    "chicken_wings": {
        "portions_g": _tiers(180),
        "per_100g": {"calories": 290, "carbs": 0, "protein": 26.86, "fats": 19.46},
        "source": "USDA_FoodData_Central",
    },
    "chicken_roast": {
        "portions_g": _tiers(200),
        "per_100g": {"calories": 237, "carbs": 0, "protein": 27.07, "fats": 13.49},
        "source": "USDA_FoodData_Central",
    },
}


def get_portion_grams(dish_name: str, area_ratio: float) -> str:
    """Area-ratio (0-1) ko small/medium/large portion category mein map karta hai.
    Yeh thresholds abhi generic hain — real test-images se tune karne honge."""
    if area_ratio < 0.15:
        return "small"
    elif area_ratio < 0.30:
        return "medium"
    else:
        return "large"


def calculate_nutrition(dish_name: str, weight_grams: float) -> dict:
    """Weight (grams) se calories/macros calculate karta hai."""
    if dish_name not in REFERENCE_DATA:
        raise ValueError(f"Unknown dish: {dish_name}")

    per_100g = REFERENCE_DATA[dish_name]["per_100g"]
    factor = weight_grams / 100.0

    return {
        "calories": round(per_100g["calories"] * factor, 1),
        "carbs": round(per_100g["carbs"] * factor, 1),
        "protein": round(per_100g["protein"] * factor, 1),
        "fats": round(per_100g["fats"] * factor, 1),
    }