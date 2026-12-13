"""
NutriX — Reference Nutrition Data
===================================
Per-100g calorie/macro values, portion types and gram units for the 46
dishes the 47-class classifier can name (the 47th class, "other", is a
catch-all with no entry here).

SOURCE OF THE NUMBERS (keep this comment, reference it in the FYP report):
- Every value below is copied exactly, unrounded, from
  NutriX_Dish_Data_Final.csv (one row per class; the full sheet with all
  sources and notes is NutriX_Portion_Data_Verified.xlsx). Do not edit a
  number here without changing the CSV first;
  tests/test_reference_data.py checks every number against the CSV.
- Where the values come from, per dish (see each entry's `source` and
  `source_link`): Pakistani lab studies (Khan et al. 2019, Progress in
  Nutrition; Bibi et al. 2024, Sarhad Journal of Agriculture), USDA
  FoodData Central, UK CoFID (McCance & Widdowson), brand pack labels, and
  secondary nutrition sites.

Portions — "photo suggests, user confirms":
- A single photo has no scale and no depth, so the photo only SUGGESTS a
  portion and the user confirms it in one tap in the app.
- get_portion_tier(): the dish's own food-mask coverage cut-offs (its 25th
  and 75th percentiles, measured with the v2 U-Net on about 38 photos per
  dish) turn the photo's whole-image mask coverage into small / medium /
  large. (The old fixed 0.15 / 0.30 cut-offs put 59% of dish photos in
  "large": coverage differs a lot by dish, e.g. kulfi 12%, mutanjan 56%.)
- suggest_portion(): the tier becomes an answer to the dish's own
  question, by portion_type:
      pieces  -> "Kitne pieces?"      small 1, medium 1, large 2
      katori  -> "Katori ya Plate?"   katori: small 1/2, medium 1, large 1 1/2
                                      plate:  small 1/4, medium 1/2, large 3/4
      chamach -> "Kitne chamach?"     small 1, medium 1, large 2
- grams_for_portion(): pieces x grams/piece, katori x grams/katori,
  plate fraction x grams/plate, chamach x grams/chamach.
- portions_g small/medium/large is kept so the existing /analyze response
  keys keep working. Medium = the dish's medium suggestion (1 piece,
  1 katori, 1 chamach, or 1/2 plate for the plate-default dishes biryani,
  pulao, fried rice, mutanjan). Small and large follow the Swedish Food
  Agency (Livsmedelsverket) 50% / 100% / 150% tier scheme, also used in a
  2024 peer-reviewed food-portion study:
      small = medium * 0.5,   large = medium * 1.5   (1 decimal)

mutton_chops is a legacy entry from the old 10-class model. It is not a
prediction class any more; it stays, unchanged, only so meals already
logged with it still display.
"""

# Grams of one plate = PLATE_IN_KATORI x grams of one katori, for every
# katori-type dish. This is an ESTIMATE, not a measurement: a 26 cm plate
# with a 1.5-2 cm food layer holds about 470-630 ml, and 1 katori = 1 cup =
# 240 ml. Kept as one named constant so a later water test on real plates
# can change it in one place.
PLATE_IN_KATORI = 2

# The suggested answer for each tier, per question type.
PORTION_AMOUNT_BY_TIER = {
    "pieces": {"small": 1, "medium": 1, "large": 2},
    "chamach": {"small": 1, "medium": 1, "large": 2},
    "katori": {"small": 0.5, "medium": 1, "large": 1.5},
    "plate": {"small": 0.25, "medium": 0.5, "large": 0.75},
}


def _tiers(medium: float) -> dict:
    """Small/Medium/Large grams from the standard (medium) serving, per the
    Swedish Food Agency 50% / 100% / 150% portion scheme."""
    return {
        "small": round(medium * 0.5, 1),
        "medium": medium,
        "large": round(medium * 1.5, 1),
    }


REFERENCE_DATA = {
    'bhakarwadi': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 200.0},
        "per_100g": {"calories": 549.0, "carbs": 49.89, "protein": 7.77, "fats": 34.22},
        "source": "Haldiram's Mini Bhakarwadi label via FatSecret (nutrition); TarlaDalal (secondary) (weight)",
        "source_link": 'https://www.fatsecret.co.in/calories-nutrition/haldirams/mini-bhakarwadi/100g',
        "coverage": {"small_below": 0.24, "typical": 0.34, "large_above": 0.48},
    },
    'aloo_mutter': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 240.0},
        "per_100g": {"calories": 110.0, "carbs": 13.0, "protein": 4.0, "fats": 5.0},
        "source": 'existing app value (reference_data.py)',
        "source_link": 'https://fdc.nal.usda.gov/food-details/2710067/nutrients',
        "coverage": {"small_below": 0.31, "typical": 0.42, "large_above": 0.54},
    },
    'aloo_anda': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 240.0},
        "per_100g": {"calories": 138.0, "carbs": 6.5, "protein": 7.5, "fats": 9.3},
        "source": "UK CoFID (McCance & Widdowson, govt table) via patient.info - 'Curry, egg and potato, homemade'",
        "source_link": 'https://patient.info/nutrition/foods/curry-egg-and-potato-homemade',
        "coverage": {"small_below": 0.27, "typical": 0.41, "large_above": 0.61},
    },
    'aloo_gosht': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 240.0},
        "per_100g": {"calories": 199.34, "carbs": 10.8, "protein": 4.76, "fats": 15.23},
        "source": "Khan et al. 2019, Progress in Nutrition 21(2) - lab analysis (AOAC), KP Pakistan ('Potato meat (aloo gosht)')",
        "source_link": 'https://www.mattioli1885journals.com/index.php/progressinnutrition/article/download/6928/7720/31616',
        "coverage": {"small_below": 0.33, "typical": 0.48, "large_above": 0.6},
    },
    'aloo_shimla_mirch': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 240.0},
        "per_100g": {"calories": 125.53, "carbs": 8.72, "protein": 1.41, "fats": 9.33},
        "source": 'final_consolidated_dataset.xlsx Excel row 37 (Indian_Food_Nutrition_Processed, "Potato capsicum (Shimla mirch aloo)")',
        "source_link": 'local file: final_consolidated_dataset.xlsx, Excel row 37',
        "coverage": {"small_below": 0.27, "typical": 0.39, "large_above": 0.55},
    },
    'aloo_gobi': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 240.0},
        "per_100g": {"calories": 125.0, "carbs": 15.0, "protein": 3.0, "fats": 6.0},
        "source": 'existing app value (reference_data.py)',
        "source_link": 'https://fdc.nal.usda.gov/food-details/2710067/nutrients',
        "coverage": {"small_below": 0.25, "typical": 0.4, "large_above": 0.52},
    },
    'aloo_keema': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 240.0},
        "per_100g": {"calories": 192.81, "carbs": 16.45, "protein": 5.42, "fats": 11.71},
        "source": 'nahi mila (nutrition)',
        "source_link": 'https://www.mattioli1885journals.com/index.php/progressinnutrition/article/download/6928/7720/31616',
        "coverage": {"small_below": 0.29, "typical": 0.44, "large_above": 0.6},
    },
    'bhindi': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 165.0},
        "per_100g": {"calories": 130.0, "carbs": 10.0, "protein": 3.0, "fats": 8.0},
        "source": 'existing app value (reference_data.py)',
        "source_link": 'https://fdc.nal.usda.gov/food-details/2709947/nutrients',
        "coverage": {"small_below": 0.27, "typical": 0.45, "large_above": 0.54},
    },
    'bhutta': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 103.0},
        "per_100g": {"calories": 100.0, "carbs": 21.0, "protein": 3.0, "fats": 1.0},
        "source": 'existing app value (reference_data.py)',
        "source_link": 'https://www.eatthismuch.com/calories/corn-1947?a=1%3A2',
        "coverage": {"small_below": 0.15, "typical": 0.25, "large_above": 0.32},
    },
    'biryani': {
        "portion_type": 'katori',
        "default_container": 'plate',
        "units_g": {'katori': 196.0},
        "per_100g": {"calories": 165.0, "carbs": 20.0, "protein": 9.0, "fats": 6.0},
        "source": 'existing app value (reference_data.py)',
        "source_link": 'https://fdc.nal.usda.gov/food-details/2706538/nutrients',
        "coverage": {"small_below": 0.25, "typical": 0.33, "large_above": 0.46},
    },
    'boiled_egg': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 50.0},
        "per_100g": {"calories": 155.0, "carbs": 1.12, "protein": 12.58, "fats": 10.61},
        "source": "USDA FoodData Central (SR Legacy FDC 173424, 'Egg, whole, cooked, hard-boiled') - mirror: MyFoodData",
        "source_link": 'https://tools.myfooddata.com/print/173424-173424/wt3-wt3',
        "coverage": {"small_below": 0.23, "typical": 0.35, "large_above": 0.42},
    },
    'champain': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 64.0},
        "per_100g": {"calories": 316.0, "carbs": 0.0, "protein": 25.17, "fats": 23.08},
        "source": "USDA SR Legacy 17024 ('Lamb, domestic, loin, lean and fat, 1/4in trim, cooked, broiled')",
        "source_link": 'https://happyforks.com/food/lamb/4139',
        "coverage": {"small_below": 0.16, "typical": 0.24, "large_above": 0.45},
    },
    'chana_masala': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 245.0},
        "per_100g": {"calories": 182.52, "carbs": 19.26, "protein": 4.15, "fats": 9.88},
        "source": "Khan et al. 2019, Progress in Nutrition 21(2) - lab analysis (AOAC), KP Pakistan ('Chickpea (choley)'); katori: USDA FNDDS",
        "source_link": 'https://www.mattioli1885journals.com/index.php/progressinnutrition/article/download/6928/7720/31616',
        "coverage": {"small_below": 0.28, "typical": 0.4, "large_above": 0.56},
    },
    'chapli_kabab': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 75.0},
        "per_100g": {"calories": 279.0, "carbs": 13.6, "protein": 12.2, "fats": 19.5},
        "source": "Khan et al. 2019, Progress in Nutrition 21(2) - lab analysis, KP Pakistan (nutrition); K&N's label (weight)",
        "source_link": 'https://www.mattioli1885journals.com/index.php/progressinnutrition/article/download/6928/7720/31616',
        "coverage": {"small_below": 0.28, "typical": 0.4, "large_above": 0.53},
    },
    'chicken_manchurian': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 245.0},
        "per_100g": {"calories": 230.0, "carbs": 17.36, "protein": 20.6, "fats": 8.17},
        "source": 'FatSecret (secondary)',
        "source_link": 'https://fatsecret.com.sg/calories-nutrition/generic/chicken-manchurian',
        "coverage": {"small_below": 0.34, "typical": 0.42, "large_above": 0.5},
    },
    'chicken_roast': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 114.0},
        "per_100g": {"calories": 237.0, "carbs": 0.0, "protein": 27.07, "fats": 13.49},
        "source": 'existing app value (reference_data.py)',
        "source_link": 'https://android.fatsecret.com/calories-nutrition/usda/chicken-leg-meat-and-skin-(broilers-or-fryers-roasted-cooked)',
        "coverage": {"small_below": 0.25, "typical": 0.32, "large_above": 0.45},
    },
    'chicken_tikka': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 95.0},
        "per_100g": {"calories": 214.0, "carbs": 2.0, "protein": 27.0, "fats": 11.0},
        "source": "UK CoFID via patient.info ('Curry, chicken tandoori, retail, reheated') - nutrition; USDA SR Legacy - weight",
        "source_link": 'https://patient.info/nutrition/foods/curry-chicken-tandoori-retail-reheated',
        "coverage": {"small_below": 0.19, "typical": 0.28, "large_above": 0.39},
    },
    'chicken_white_karahi': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 240.0},
        "per_100g": {"calories": 229.0, "carbs": 2.4, "protein": 12.6, "fats": 18.9},
        "source": 'nahi mila (nutrition)',
        "source_link": 'https://fdc.nal.usda.gov/food-details/2706437/nutrients',
        "coverage": {"small_below": 0.35, "typical": 0.48, "large_above": 0.71},
    },
    'chicken_wings': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 34.0},
        "per_100g": {"calories": 290.0, "carbs": 0.0, "protein": 26.86, "fats": 19.46},
        "source": 'existing app value (reference_data.py)',
        "source_link": 'https://www.eatthismuch.com/food/nutrition/chicken-wing,492/',
        "coverage": {"small_below": 0.14, "typical": 0.25, "large_above": 0.42},
    },
    'daal_mash': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 240.0},
        "per_100g": {"calories": 272.06, "carbs": 21.21, "protein": 6.36, "fats": 17.98},
        "source": "Khan et al. 2019, Progress in Nutrition 21(2) - lab analysis (AOAC), KP Pakistan; katori: USDA FNDDS 'Dal'",
        "source_link": 'https://www.mattioli1885journals.com/index.php/progressinnutrition/article/download/6928/7720/31616',
        "coverage": {"small_below": 0.2, "typical": 0.31, "large_above": 0.52},
    },
    'finger_fish': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 28.0},
        "per_100g": {"calories": 277.0, "carbs": 21.66, "protein": 11.01, "fats": 16.23},
        "source": "USDA SR Legacy ('Fish, fish sticks, frozen, prepared', FDC 174195)",
        "source_link": 'https://happyforks.com/food/fish-sticks/2625',
        "coverage": {"small_below": 0.22, "typical": 0.27, "large_above": 0.44},
    },
    'fried_egg': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 46.0},
        "per_100g": {"calories": 196.0, "carbs": 0.83, "protein": 13.61, "fats": 14.84},
        "source": "USDA SR Legacy (NDB 1128, 'Egg, whole, cooked, fried') - mirror: ReciPal",
        "source_link": 'https://www.recipal.com/ingredients/191-nutrition-facts-calories-protein-carbs-fat-egg-whole-cooked-fried',
        "coverage": {"small_below": 0.11, "typical": 0.2, "large_above": 0.39},
    },
    'fried_rice': {
        "portion_type": 'katori',
        "default_container": 'plate',
        "units_g": {'katori': 198.0},
        "per_100g": {"calories": 174.0, "carbs": 32.5, "protein": 3.84, "fats": 3.19},
        "source": "USDA FNDDS 'Rice, fried, NFS' (FDC 2708952)",
        "source_link": 'https://fdc.nal.usda.gov/food-details/2708952/nutrients',
        "coverage": {"small_below": 0.27, "typical": 0.37, "large_above": 0.53},
    },
    'gajar_ka_halwa': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 221.0},
        "per_100g": {"calories": 270.0, "carbs": 28.0, "protein": 4.0, "fats": 16.0},
        "source": 'existing app value (reference_data.py)',
        "source_link": 'https://www.fatsecret.co.uk/calories-nutrition/generic/halwa?frc=True',
        "coverage": {"small_below": 0.25, "typical": 0.33, "large_above": 0.53},
    },
    'gulab_jamun': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 45.0},
        "per_100g": {"calories": 320.0, "carbs": 45.0, "protein": 4.0, "fats": 14.0},
        "source": 'existing app value (reference_data.py)',
        "source_link": 'https://foods.fatsecret.com/calories-nutrition/generic/gulab-jamun',
        "coverage": {"small_below": 0.12, "typical": 0.18, "large_above": 0.32},
    },
    'haleem': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 240.0},
        "per_100g": {"calories": 158.3, "carbs": 14.5, "protein": 10.9, "fats": 6.3},
        "source": 'Bibi et al. 2024, Sarhad J. Agriculture 40(4) - lab analysis (AOAC), Univ. of Agriculture Peshawar; katori: FatSecret (secondary)',
        "source_link": 'https://researcherslinks.com/current-issues/Development-and-Optimization-of-a-Meal-Planning/14/1/10113/html',
        "coverage": {"small_below": 0.24, "typical": 0.34, "large_above": 0.52},
    },
    'hari_chutney': {
        "portion_type": 'chamach',
        "default_container": None,
        "units_g": {'chamach': 15.0},
        "per_100g": {"calories": 40.8, "carbs": 4.5, "protein": 3.8, "fats": 0.9},
        "source": "Clearcals (secondary) - 'Mint coriander chutney'",
        "source_link": 'https://clearcals.com/recipes/mint-coriander-chutney',
        "coverage": {"small_below": 0.14, "typical": 0.23, "large_above": 0.29},
    },
    'imarti': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 50.0},
        "per_100g": {"calories": 226.0, "carbs": 31.7, "protein": 3.1, "fats": 10.6},
        "source": 'FatSecret (secondary)',
        "source_link": 'https://www.fatsecret.co.in/calories-nutrition/generic/imarti',
        "coverage": {"small_below": 0.28, "typical": 0.42, "large_above": 0.6},
    },
    'kachumar_salad': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 112.0},
        "per_100g": {"calories": 45.0, "carbs": 4.9, "protein": 0.6, "fats": 2.7},
        "source": "UK CoFID via patient.info - 'Salad, tomato and onion' (nutrition); Clearcals (secondary) (katori)",
        "source_link": 'https://patient.info/nutrition/foods/salad-tomato-and-onion',
        "coverage": {"small_below": 0.32, "typical": 0.44, "large_above": 0.48},
    },
    'kaju_katli': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 12.0},
        "per_100g": {"calories": 479.0, "carbs": 56.2, "protein": 10.3, "fats": 23.1},
        "source": "Haldiram's Kaju Katli pack label",
        "source_link": 'https://www.qualityfoodsonline.com/products/kaju-roll',
        "coverage": {"small_below": 0.19, "typical": 0.32, "large_above": 0.37},
    },
    'kulfi': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 45.0},
        "per_100g": {"calories": 457.0, "carbs": 14.0, "protein": 5.7, "fats": 42.0},
        "source": 'UK CoFID (McCance & Widdowson, govt table) via patient.info - USDA mein kulfi nahi hai',
        "source_link": 'https://patient.info/nutrition/foods/kulfi-homemade',
        "coverage": {"small_below": 0.08, "typical": 0.12, "large_above": 0.17},
    },
    'motichoor_laddu': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 30.0},
        "per_100g": {"calories": 410.0, "carbs": 60.6, "protein": 3.8, "fats": 16.5},
        "source": "Haldiram's Motichoor Ladoo pack label",
        "source_link": 'https://www.qualityfoodsonline.com/collections/all/products/motichoor-ladoo',
        "coverage": {"small_below": 0.22, "typical": 0.3, "large_above": 0.45},
    },
    'mutanjan': {
        "portion_type": 'katori',
        "default_container": 'plate',
        "units_g": {'katori': 220.0},
        "per_100g": {"calories": 214.0, "carbs": 31.0, "protein": 3.0, "fats": 9.5},
        "source": 'nahi mila',
        "source_link": 'https://fatsecret.co.za/calories-nutrition/generic/zarda',
        "coverage": {"small_below": 0.29, "typical": 0.56, "large_above": 0.68},
    },
    'naan_khatai': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 30.0},
        "per_100g": {"calories": 462.0, "carbs": 53.0, "protein": 6.23, "fats": 25.0},
        "source": 'Karachi Bakery Fruit Nankhatai pack label (nutrition); FatSecret (secondary) (weight)',
        "source_link": 'https://www.swiggy.com/instamart/p/karachi-bakery-fruit-nankathai-Z3Q3Q2EQOU',
        "coverage": {"small_below": 0.24, "typical": 0.32, "large_above": 0.55},
    },
    'namak_paray': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 102.5},
        "per_100g": {"calories": 607.0, "carbs": 42.9, "protein": 7.1, "fats": 42.9},
        "source": 'Deep Foods Namak Para label (USDA Branded) (nutrition); Clearcals (secondary) (katori)',
        "source_link": 'https://www.nutritionvalue.org/Namak_para_by_Deep_Foods_Inc._1308756_nutritional_value.html',
        "coverage": {"small_below": 0.33, "typical": 0.42, "large_above": 0.6},
    },
    'nihari': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 240.0},
        "per_100g": {"calories": 172.07, "carbs": 7.06, "protein": 6.24, "fats": 13.21},
        "source": 'Khan et al. 2019, Progress in Nutrition 21(2) - lab analysis (AOAC), KP Pakistan; katori: FatSecret (secondary)',
        "source_link": 'https://www.mattioli1885journals.com/index.php/progressinnutrition/article/download/6928/7720/31616',
        "coverage": {"small_below": 0.2, "typical": 0.3, "large_above": 0.4},
    },
    'omelette': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 122.0},
        "per_100g": {"calories": 154.0, "carbs": 0.64, "protein": 10.57, "fats": 11.66},
        "source": "USDA FoodData Central (FDC 172185, 'Egg, whole, cooked, omelet') - mirror: FoodStruct",
        "source_link": 'https://foodstruct.com/food/omelette/1-large',
        "coverage": {"small_below": 0.17, "typical": 0.25, "large_above": 0.39},
    },
    'onion_rings': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 50.0},
        "per_100g": {"calories": 352.0, "carbs": 39.94, "protein": 4.19, "fats": 19.82},
        "source": "USDA FNDDS 'Fried onion rings' (FDC 2710055)",
        "source_link": 'https://fdc.nal.usda.gov/food-details/2710055/nutrients',
        "coverage": {"small_below": 0.35, "typical": 0.46, "large_above": 0.65},
    },
    'palak_gosht': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 200.0},
        "per_100g": {"calories": 94.0, "carbs": 3.6, "protein": 11.0, "fats": 4.4},
        "source": "UK CoFID via patient.info - 'Curry, beef and spinach, homemade'",
        "source_link": 'https://patient.info/nutrition/foods/curry-beef-and-spinach-homemade',
        "coverage": {"small_below": 0.29, "typical": 0.37, "large_above": 0.45},
    },
    'paye': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 240.0},
        "per_100g": {"calories": 166.2, "carbs": 12.0, "protein": 12.9, "fats": 7.4},
        "source": "Bibi et al. 2024, Sarhad J. Agriculture 40(4) - lab analysis (AOAC), Univ. of Agriculture Peshawar ('Siri paya')",
        "source_link": 'https://researcherslinks.com/current-issues/Development-and-Optimization-of-a-Meal-Planning/14/1/10113/html',
        "coverage": {"small_below": 0.38, "typical": 0.5, "large_above": 0.63},
    },
    'phirni': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 260.0},
        "per_100g": {"calories": 116.12, "carbs": 16.11, "protein": 3.49, "fats": 4.34},
        "source": 'final_consolidated_dataset.xlsx Excel row 766 (Indian_Food_Nutrition_Processed, "Phirni")',
        "source_link": 'local file: final_consolidated_dataset.xlsx, Excel row 766',
        "coverage": {"small_below": 0.18, "typical": 0.25, "large_above": 0.32},
    },
    'pulao': {
        "portion_type": 'katori',
        "default_container": 'plate',
        "units_g": {'katori': 206.0},
        "per_100g": {"calories": 180.98, "carbs": 22.21, "protein": 5.82, "fats": 7.65},
        "source": "Khan et al. 2019, Progress in Nutrition 21(2) - lab analysis (AOAC), KP Pakistan ('Beef pulao'); katori: USDA FNDDS 'Rice pilaf'",
        "source_link": 'https://www.mattioli1885journals.com/index.php/progressinnutrition/article/download/6928/7720/31616',
        "coverage": {"small_below": 0.42, "typical": 0.52, "large_above": 0.66},
    },
    'rasgulla': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 50.0},
        "per_100g": {"calories": 273.0, "carbs": 51.0, "protein": 5.0, "fats": 5.5},
        "source": "Aavin (Tamil Nadu Govt dairy) pack label - nutrition; Haldiram's label - piece weight",
        "source_link": 'https://aavin.tn.gov.in/sweets/-/asset_publisher/aUeiWRs5sODN/content/rasgulla',
        "coverage": {"small_below": 0.14, "typical": 0.25, "large_above": 0.4},
    },
    'seekh_kebab': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 71.0},
        "per_100g": {"calories": 197.0, "carbs": 4.23, "protein": 28.2, "fats": 7.04},
        "source": 'Shahnawaz Lamb Seekh Kebab label (Open Food Facts)',
        "source_link": 'https://world.openfoodfacts.org/product/0893101001041',
        "coverage": {"small_below": 0.18, "typical": 0.31, "large_above": 0.42},
    },
    'sohan_halwa': {
        "portion_type": 'pieces',
        "default_container": None,
        "units_g": {'piece': 40.0},
        "per_100g": {"calories": 475.0, "carbs": 57.5, "protein": 7.0, "fats": 23.5},
        "source": 'Hafiz Sweets (Multan) website',
        "source_link": 'https://hafizhalwa.com/blogs/information/hafiz-sohan-halwa-calories-amp-nutrition-facts',
        "coverage": {"small_below": 0.26, "typical": 0.35, "large_above": 0.49},
    },
    'suji_halwa': {
        "portion_type": 'katori',
        "default_container": 'katori',
        "units_g": {'katori': 221.0},
        "per_100g": {"calories": 332.6, "carbs": 46.5, "protein": 3.0, "fats": 15.8},
        "source": "Bibi et al. 2024, Sarhad J. Agriculture 40(4) - lab analysis (AOAC), Univ. of Agriculture Peshawar ('Halwa' = suji); katori: FatSecret (secondary)",
        "source_link": 'https://researcherslinks.com/current-issues/Development-and-Optimization-of-a-Meal-Planning/14/1/10113/html',
        "coverage": {"small_below": 0.29, "typical": 0.35, "large_above": 0.5},
    },
    # Legacy (old 10-class model), unchanged. Not a prediction class.
    "mutton_chops": {
        "portions_g": _tiers(150),
        "per_100g": {"calories": 280, "carbs": 3, "protein": 25, "fats": 19},
        "source": "secondary_estimate",
    },
}


def get_portion_tier(dish_name: str, coverage: float) -> str:
    """Whole-image food-mask coverage (0-1) -> "small" / "medium" /
    "large", using the dish's own coverage cut-offs."""
    cuts = REFERENCE_DATA[dish_name]["coverage"]
    if coverage < cuts["small_below"]:
        return "small"
    if coverage > cuts["large_above"]:
        return "large"
    return "medium"


def suggest_portion(dish_name: str, tier: str, container: str = None) -> dict:
    """The suggested answer for the dish's portion question, e.g.
    {"pieces": 2}, {"chamach": 1} or {"container": "katori", "amount": 1}.
    For katori-type dishes `container` defaults to the dish's
    default_container."""
    entry = REFERENCE_DATA[dish_name]
    portion_type = entry["portion_type"]
    if portion_type in ("pieces", "chamach"):
        return {portion_type: PORTION_AMOUNT_BY_TIER[portion_type][tier]}
    container = container or entry["default_container"]
    return {"container": container, "amount": PORTION_AMOUNT_BY_TIER[container][tier]}


def grams_for_portion(dish_name: str, portion: dict) -> float:
    """Grams for an answer to the dish's portion question (the shape
    suggest_portion() returns)."""
    units = REFERENCE_DATA[dish_name]["units_g"]
    if "pieces" in portion:
        grams = portion["pieces"] * units["piece"]
    elif "chamach" in portion:
        grams = portion["chamach"] * units["chamach"]
    elif portion["container"] == "plate":
        grams = portion["amount"] * units["katori"] * PLATE_IN_KATORI
    else:
        grams = portion["amount"] * units["katori"]
    return round(grams, 1)


def _complete_entries():
    """Derives each dish's plate grams (from PLATE_IN_KATORI) and its
    portions_g (from its medium suggestion)."""
    for dish_name, entry in REFERENCE_DATA.items():
        units = entry.get("units_g")
        if units is None:  # legacy entry
            continue
        if "katori" in units:
            units["plate"] = units["katori"] * PLATE_IN_KATORI
        medium = grams_for_portion(dish_name, suggest_portion(dish_name, "medium"))
        entry["portions_g"] = _tiers(medium)


_complete_entries()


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
