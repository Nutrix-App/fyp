"""Loads the trained classification and segmentation models once (singletons)."""

from pathlib import Path

import timm
import torch
import segmentation_models_pytorch as smp

MODELS_DIR = Path(__file__).resolve().parent.parent / "models"
DEVICE = torch.device("cuda" if torch.cuda.is_available() else "cpu")

# Retrained 11-class classifier (10 dishes + "other"). Its checkpoint is a
# dict, NOT a bare state_dict like the old 10-class model — see
# load_classification_model() for the keys we read.
_CLASSIFIER_FILENAME = "Nutrix_EfficientNetB0_final.pth"

_classification_model = None
_classification_class_names = None
_segmentation_model = None


def load_classification_model():
    global _classification_model, _classification_class_names
    if _classification_model is None:
        checkpoint = torch.load(MODELS_DIR / _CLASSIFIER_FILENAME, map_location=DEVICE)

        # Read everything shape-relevant straight from the checkpoint so a
        # future retrain (more classes, reordered labels) keeps working
        # without touching this file. class_mapping.py's CLASS_NAMES is a
        # human-readable mirror, not the runtime source of truth.
        class_names = list(checkpoint["class_names"])
        num_classes = checkpoint.get("num_classes", len(class_names))

        model = timm.create_model("efficientnet_b0", pretrained=False, num_classes=num_classes)
        model.load_state_dict(checkpoint["model_state_dict"])
        model.to(DEVICE)
        model.eval()

        _classification_model = model
        _classification_class_names = class_names
    return _classification_model


def get_classification_class_names():
    """The classifier's label list, in training-time index order, read
    directly from the checkpoint. Loads the model on first call if needed."""
    if _classification_class_names is None:
        load_classification_model()
    return _classification_class_names


def load_segmentation_model():
    global _segmentation_model
    if _segmentation_model is None:
        model = smp.Unet(encoder_name="resnet34", encoder_weights=None, in_channels=3, classes=1)
        state_dict = torch.load(MODELS_DIR / "best_unet_model.pth", map_location=DEVICE)
        model.load_state_dict(state_dict)
        model.to(DEVICE)
        model.eval()
        _segmentation_model = model
    return _segmentation_model
