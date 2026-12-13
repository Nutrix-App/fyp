"""Tests that load the real model files: the startup class-list check and a
one-photo smoke test. Skipped if a model file or the photo is missing."""

from pathlib import Path

import pytest
from PIL import Image

from config.class_mapping import CLASS_NAME_MAPPING, CLASS_NAMES
from config.reference_data import REFERENCE_DATA
from services import model_loader

CLASSIFIER = model_loader.MODELS_DIR / model_loader._CLASSIFIER_FILENAME
SEGMENTER = model_loader.MODELS_DIR / model_loader._SEGMENTATION_FILENAME
PHOTO = Path(__file__).resolve().parent.parent / "test-image" / "Gulab_Jamun_2.jpg"

needs_models = pytest.mark.skipif(
    not (CLASSIFIER.exists() and SEGMENTER.exists()), reason="model .pth file missing"
)

# Section 3 of NutriX_App_47_Classes_Prompt.md, in checkpoint order:
# (raw class name, app key). Written out here, not imported, so the test
# checks the code against the spec.
SECTION_3 = [
    ("Bhakr wadi", "bhakarwadi"),
    ("alo mutter", "aloo_mutter"),
    ("alo_anda", "aloo_anda"),
    ("alo_ghost", "aloo_gosht"),
    ("alo_shimla", "aloo_shimla_mirch"),
    ("aloo gobi", "aloo_gobi"),
    ("aloo_keema", "aloo_keema"),
    ("bhindi", "bhindi"),
    ("bhutta", "bhutta"),
    ("biryani", "biryani"),
    ("boiled_Egg", "boiled_egg"),
    ("champain", "champain"),
    ("channa_masala", "chana_masala"),
    ("chapli_kabab", "chapli_kabab"),
    ("chicken_manchorian", "chicken_manchurian"),
    ("chicken_roast", "chicken_roast"),
    ("chicken_tikka", "chicken_tikka"),
    ("chicken_white_karahi", "chicken_white_karahi"),
    ("chicken_wings", "chicken_wings"),
    ("daal_mash", "daal_mash"),
    ("finger_fish", "finger_fish"),
    ("fried_egg", "fried_egg"),
    ("fried_rice", "fried_rice"),
    ("gajar_ka_ halwa", "gajar_ka_halwa"),
    ("gulab_jamun", "gulab_jamun"),
    ("haleem", "haleem"),
    ("hari chatni", "hari_chutney"),
    ("imarti", "imarti"),
    ("kachomar_salad", "kachumar_salad"),
    ("kaju_katliii", "kaju_katli"),
    ("kulfi", "kulfi"),
    ("motichur_ka_ladu", "motichoor_laddu"),
    ("mutanjan", "mutanjan"),
    ("naan_khatai", "naan_khatai"),
    ("namak_para", "namak_paray"),
    ("nihari", "nihari"),
    ("omelette", "omelette"),
    ("onion_rings", "onion_rings"),
    ("others", "other"),
    ("palak_ghost", "palak_gosht"),
    ("paye", "paye"),
    ("phirni", "phirni"),
    ("pulao", "pulao"),
    ("rasgulla", "rasgulla"),
    ("seekh_kebab", "seekh_kebab"),
    ("sohan_halwa", "sohan_halwa"),
    ("soji_halwa", "suji_halwa"),
]


def test_section_3_has_47_classes():
    assert len(SECTION_3) == 47


def test_code_class_list_and_mapping_equal_section_3():
    assert CLASS_NAMES == [raw for raw, _ in SECTION_3]
    for raw, key in SECTION_3:
        assert CLASS_NAME_MAPPING[raw] == key


def test_every_non_other_key_has_reference_data():
    keys = [key for _, key in SECTION_3 if key != "other"]
    assert len(keys) == 46
    missing = [key for key in keys if key not in REFERENCE_DATA]
    assert missing == []
    assert "other" not in REFERENCE_DATA


@needs_models
def test_checkpoint_class_list_equals_section_3():
    model_loader.load_classification_model()  # also runs the loader's own startup assert
    assert list(model_loader.get_classification_class_names()) == [raw for raw, _ in SECTION_3]


@needs_models
@pytest.mark.skipif(not PHOTO.exists(), reason="test-image photo missing")
def test_smoke_both_real_models_on_one_photo():
    from services.analyze import analyze_image

    with Image.open(PHOTO) as photo:
        result = analyze_image(photo.convert("RGB"))

    assert result["dish"] == "gulab_jamun"
    assert result["is_recognized"] is True
    assert result["portion_type"] == "pieces"
    assert result["weight_grams"] > 0
    assert result["calories"] > 0
    assert 0 < result["food_ratio"] <= 1
