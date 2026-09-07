"""Classification model output index -> dish name mapping.

CLASS_NAMES order MUST match the training notebook's class_indices exactly
(confirmed with project owner — do not reorder). This is a human-readable
mirror of the retrained 11-class checkpoint's own `class_names` list — the
runtime reads the checkpoint directly (see
services/model_loader.py's get_classification_class_names()), this list is
kept in sync for reference / offline tooling.

The 11th class, "other", is a catch-all the model was retrained on so it can
say "this is food, but not one of our 10 supported dishes" instead of
force-picking a wrong dish. It has no reference_data.py entry.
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
    "other",
]

# Maps raw training class names to reference_data.py's REFERENCE_DATA keys.
# "alo mutter" -> "aloo_mutter" and "mutton chop" -> "mutton_chops" are the
# two names that don't match by simple space->underscore conversion.
# "other" -> "other" is an identity mapping — it's a generic category, not a
# dish, so it has no REFERENCE_DATA entry and analyze.py handles it specially.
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
    "other": "other",
}
