"""Loads the trained classification and segmentation models once (singletons)."""

from pathlib import Path

import timm
import torch
import segmentation_models_pytorch as smp

from config.class_mapping import CLASS_NAMES

MODELS_DIR = Path(__file__).resolve().parent.parent / "models"
DEVICE = torch.device("cuda" if torch.cuda.is_available() else "cpu")

# 47-class classifier (46 dishes + "others"),
# SHA-256 8de308c2f80b4789feda3b6b56c85a7f4ee605bcc587f4bb1fd75211287f2409.
# The previous 11-class model is kept as Nutrix_EfficientNetB0_final_old_11class.pth.
_CLASSIFIER_FILENAME = "NutriX_EfficientNetB0_47_last_20261209_1542_CHECK.pth"

# U-Net v2 (efficientnet-b0 encoder, trained at 512x512, non-food fine-tune),
# SHA-256 896dcc40ad366d8a64fb30b82b0bb5af110691edc65583a32d0b357f69224092.
# Its inference_config.json / metrics.json / history.json / before.json sit
# next to it in models/. The previous ResNet34 U-Net is kept as
# best_unet_model_old_resnet34_pre_v2.pth.
_SEGMENTATION_FILENAME = "unet_v2_best_model.pth"

_classification_model = None
_classification_class_names = None
_classifier_settings = None
_segmentation_model = None


def load_classification_model():
    global _classification_model, _classification_class_names, _classifier_settings
    if _classification_model is None:
        # weights_only=False: this checkpoint also stores numpy values (its
        # metrics/report fields), which torch's default weights_only=True
        # refuses to unpickle. Unpickling can run arbitrary code, so this is
        # safe ONLY because the file is our own trained checkpoint and its
        # SHA-256 is recorded above. Never load an untrusted .pth this way.
        checkpoint = torch.load(
            MODELS_DIR / _CLASSIFIER_FILENAME, map_location=DEVICE, weights_only=False
        )

        class_names = list(checkpoint["class_names"])
        if class_names != CLASS_NAMES:
            raise RuntimeError(
                "Classifier checkpoint class_names do not match config/class_mapping.py "
                "CLASS_NAMES. The model and the mapping are out of sync."
            )

        model = timm.create_model(
            "efficientnet_b0",
            pretrained=False,
            num_classes=checkpoint["num_classes"],
            **checkpoint["model_kwargs"],
        )
        model.load_state_dict(checkpoint["model_state_dict"], strict=True)
        model.to(DEVICE)
        model.eval()

        # Calibration and decision settings come from the checkpoint at
        # runtime, never from hard-coded copies.
        _classifier_settings = {
            "temperature": float(checkpoint["temperature"]),
            "confidence_threshold": float(checkpoint["confidence_threshold"]),
            "others_class": checkpoint["others_class"],
            "show_two_names_pairs": [tuple(pair) for pair in checkpoint["show_two_names_pairs"]],
        }
        _classification_model = model
        _classification_class_names = class_names
    return _classification_model


def get_classification_class_names():
    """The classifier's label list, in training-time index order, read
    directly from the checkpoint. Loads the model on first call if needed."""
    if _classification_class_names is None:
        load_classification_model()
    return _classification_class_names


def get_classifier_settings() -> dict:
    """temperature, confidence_threshold, others_class and
    show_two_names_pairs (raw class-name pairs), from the checkpoint."""
    if _classifier_settings is None:
        load_classification_model()
    return _classifier_settings


def load_segmentation_model():
    global _segmentation_model
    if _segmentation_model is None:
        model = smp.Unet("efficientnet-b0", encoder_weights=None, in_channels=3, classes=1)
        state_dict = torch.load(
            MODELS_DIR / _SEGMENTATION_FILENAME, map_location=DEVICE, weights_only=True
        )
        model.load_state_dict(state_dict, strict=True)
        model.to(DEVICE)
        model.eval()
        _segmentation_model = model
    return _segmentation_model
