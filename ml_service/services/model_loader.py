"""Loads the trained classification and segmentation models once (singletons)."""

from pathlib import Path

import timm
import torch
import segmentation_models_pytorch as smp

MODELS_DIR = Path(__file__).resolve().parent.parent / "models"
DEVICE = torch.device("cuda" if torch.cuda.is_available() else "cpu")

_classification_model = None
_segmentation_model = None


def load_classification_model():
    global _classification_model
    if _classification_model is None:
        model = timm.create_model("efficientnet_b0", pretrained=False, num_classes=10)
        state_dict = torch.load(MODELS_DIR / "efficientnet_food_classifier.pth", map_location=DEVICE)
        model.load_state_dict(state_dict)
        model.to(DEVICE)
        model.eval()
        _classification_model = model
    return _classification_model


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
