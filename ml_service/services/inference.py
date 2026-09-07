"""Preprocessing + forward-pass logic for both models.

Input sizes (224x224 classification, 256x256 segmentation) confirmed with
project owner against the training notebook. Normalization uses standard
ImageNet stats — both models use ImageNet-pretrained backbones (timm
EfficientNet-B0, SMP ResNet34 encoder), which is the near-universal default
for that setup; flag for review if the training notebook used something else.
"""

import numpy as np
import torch
from PIL import Image
from torchvision import transforms

from config.class_mapping import CLASS_NAME_MAPPING
from services.model_loader import (
    DEVICE,
    get_classification_class_names,
    load_classification_model,
    load_segmentation_model,
)

IMAGENET_MEAN = [0.485, 0.456, 0.406]
IMAGENET_STD = [0.229, 0.224, 0.225]

classification_transform = transforms.Compose(
    [
        transforms.Resize((224, 224)),
        transforms.ToTensor(),
        transforms.Normalize(IMAGENET_MEAN, IMAGENET_STD),
    ]
)

segmentation_transform = transforms.Compose(
    [
        transforms.Resize((256, 256)),
        transforms.ToTensor(),
        transforms.Normalize(IMAGENET_MEAN, IMAGENET_STD),
    ]
)


def predict_dish(image: Image.Image) -> tuple[str, float]:
    """Returns (dish_key, confidence) — dish_key in reference_data.py's
    format (e.g. 'aloo_mutter'), or the literal 'other' for the retrained
    model's catch-all class (not one of the 10 supported dishes).
    confidence is the softmax probability (0-1) of the predicted class."""
    model = load_classification_model()
    class_names = get_classification_class_names()
    tensor = classification_transform(image.convert("RGB")).unsqueeze(0).to(DEVICE)

    with torch.no_grad():
        logits = model(tensor)
        probs = torch.softmax(logits, dim=1)
        confidence, pred_idx = probs.max(dim=1)

    raw_name = class_names[pred_idx.item()]
    # .get() fallback: if a future checkpoint adds a label not in the
    # mapping, pass it through unchanged rather than KeyError-ing.
    dish_key = CLASS_NAME_MAPPING.get(raw_name, raw_name)
    return dish_key, confidence.item()


def predict_mask(image: Image.Image) -> np.ndarray:
    """Returns a 256x256 binary mask (1 = food, 0 = background)."""
    model = load_segmentation_model()
    tensor = segmentation_transform(image.convert("RGB")).unsqueeze(0).to(DEVICE)

    with torch.no_grad():
        logits = model(tensor)
        probs = torch.sigmoid(logits)
        mask = (probs > 0.5).squeeze().cpu().numpy().astype(np.uint8)

    return mask
