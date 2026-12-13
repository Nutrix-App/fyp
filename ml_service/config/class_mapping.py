"""Classification model output index -> dish key mapping.

The classifier is the 47-class EfficientNet-B0
(NutriX_EfficientNetB0_47_last_20261209_1542_CHECK.pth): 46 supported dishes
plus the catch-all "others" class.

CLASS_NAMES is the checkpoint's own `class_names` list, in training-time
index order, copied exactly. Some raw names have a space or a typo on purpose
("gajar_ka_ halwa", "kaju_katliii") because that is what the model was
trained with. Do not "fix" or reorder them. services/model_loader.py asserts
at startup that the checkpoint's list equals this one.

Removed on purpose: "sajji" is not a class; mantu photos were taught as
"others"; the old 10-class "mutton chop" is not in this model (its
reference_data.py entry is kept only so old meal logs still display).
"""

CLASS_NAMES = [
    "Bhakr wadi",
    "alo mutter",
    "alo_anda",
    "alo_ghost",
    "alo_shimla",
    "aloo gobi",
    "aloo_keema",
    "bhindi",
    "bhutta",
    "biryani",
    "boiled_Egg",
    "champain",
    "channa_masala",
    "chapli_kabab",
    "chicken_manchorian",
    "chicken_roast",
    "chicken_tikka",
    "chicken_white_karahi",
    "chicken_wings",
    "daal_mash",
    "finger_fish",
    "fried_egg",
    "fried_rice",
    "gajar_ka_ halwa",
    "gulab_jamun",
    "haleem",
    "hari chatni",
    "imarti",
    "kachomar_salad",
    "kaju_katliii",
    "kulfi",
    "motichur_ka_ladu",
    "mutanjan",
    "naan_khatai",
    "namak_para",
    "nihari",
    "omelette",
    "onion_rings",
    "others",
    "palak_ghost",
    "paye",
    "phirni",
    "pulao",
    "rasgulla",
    "seekh_kebab",
    "sohan_halwa",
    "soji_halwa",
]

# Raw checkpoint class name -> reference_data.py REFERENCE_DATA key.
# "others" -> "other": the catch-all is not a dish, has no REFERENCE_DATA
# entry, and analyze.py handles it specially (OTHER_DISH_KEY).
CLASS_NAME_MAPPING = {
    "Bhakr wadi": "bhakarwadi",
    "alo mutter": "aloo_mutter",
    "alo_anda": "aloo_anda",
    "alo_ghost": "aloo_gosht",
    "alo_shimla": "aloo_shimla_mirch",
    "aloo gobi": "aloo_gobi",
    "aloo_keema": "aloo_keema",
    "bhindi": "bhindi",
    "bhutta": "bhutta",
    "biryani": "biryani",
    "boiled_Egg": "boiled_egg",
    "champain": "champain",
    "channa_masala": "chana_masala",
    "chapli_kabab": "chapli_kabab",
    "chicken_manchorian": "chicken_manchurian",
    "chicken_roast": "chicken_roast",
    "chicken_tikka": "chicken_tikka",
    "chicken_white_karahi": "chicken_white_karahi",
    "chicken_wings": "chicken_wings",
    "daal_mash": "daal_mash",
    "finger_fish": "finger_fish",
    "fried_egg": "fried_egg",
    "fried_rice": "fried_rice",
    "gajar_ka_ halwa": "gajar_ka_halwa",
    "gulab_jamun": "gulab_jamun",
    "haleem": "haleem",
    "hari chatni": "hari_chutney",
    "imarti": "imarti",
    "kachomar_salad": "kachumar_salad",
    "kaju_katliii": "kaju_katli",
    "kulfi": "kulfi",
    "motichur_ka_ladu": "motichoor_laddu",
    "mutanjan": "mutanjan",
    "naan_khatai": "naan_khatai",
    "namak_para": "namak_paray",
    "nihari": "nihari",
    "omelette": "omelette",
    "onion_rings": "onion_rings",
    "others": "other",
    "palak_ghost": "palak_gosht",
    "paye": "paye",
    "phirni": "phirni",
    "pulao": "pulao",
    "rasgulla": "rasgulla",
    "seekh_kebab": "seekh_kebab",
    "sohan_halwa": "sohan_halwa",
    "soji_halwa": "suji_halwa",
}
