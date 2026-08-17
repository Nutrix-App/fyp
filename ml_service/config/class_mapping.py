"""Classification model output index -> dish name mapping.

CLASS_NAMES order MUST match the training notebook's class_indices exactly
(confirmed with project owner — do not reorder).
"""

CLASS_NAMES = [
    "alo mutter",
    "aloo gobi",
    "bhindi",
    "bhutta",
    "biryani",
    "chicken roast",
    "chicken wings",
    "gajar ka halwa",
    "gulab jamun",
    "mutton chop",
]

# Maps raw training class names to reference_data.py's REFERENCE_DATA keys.
# "alo mutter" -> "aloo_mutter" and "mutton chop" -> "mutton_chops" are the
# two names that don't match by simple space->underscore conversion.
CLASS_NAME_MAPPING = {
    "alo mutter": "aloo_mutter",
    "aloo gobi": "aloo_gobi",
    "bhindi": "bhindi",
    "bhutta": "bhutta",
    "biryani": "biryani",
    "chicken roast": "chicken_roast",
    "chicken wings": "chicken_wings",
    "gajar ka halwa": "gajar_ka_halwa",
    "gulab jamun": "gulab_jamun",
    "mutton chop": "mutton_chops",
}
