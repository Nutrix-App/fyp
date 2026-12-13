"""Preprocessing + forward-pass logic for both models.

Both pipelines below must match training exactly; a mismatch silently lowers
accuracy instead of failing.

Classifier (47-class EfficientNet-B0), as stored in the checkpoint's
`preprocess` field:
  EXIF transpose -> transparent background pasted on white -> RGB ->
  Resize(256) on the short side (bilinear) -> CenterCrop(224) -> ImageNet
  mean/std. Then softmax(logits / temperature).

Segmentation (U-Net v2, efficientnet-b0), per models/inference_config.json:
  EXIF transpose -> RGB -> stretch to 512x512 (bilinear, no letterbox) ->
  /255 -> ImageNet mean/std. Sigmoid > SEG_THRESHOLD, then the 512 mask is
  downsized to the 256x256 mask analyze.py and plate_detection.py expect.
"""

import numpy as np
import torch
from PIL import Image, ImageOps
from torchvision import transforms

from config.class_mapping import CLASS_NAME_MAPPING
from services.model_loader import (
    DEVICE,
    get_classification_class_names,
    get_classifier_settings,
    load_classification_model,
    load_segmentation_model,
)

IMAGENET_MEAN = [0.485, 0.456, 0.406]
IMAGENET_STD = [0.229, 0.224, 0.225]

# U-Net v2 sizes and threshold, from models/inference_config.json
# ("image_size": 512, "threshold": 0.45).
SEG_INPUT_SIZE = 512
SEG_THRESHOLD = 0.45
SEG_OUTPUT_SIZE = 256  # the mask size analyze.py and plate_detection.py expect

OTHER_DISH_KEY = "other"

classification_transform = transforms.Compose(
    [
        transforms.Resize(256, interpolation=transforms.InterpolationMode.BILINEAR),
        transforms.CenterCrop(224),
        transforms.ToTensor(),
        transforms.Normalize(IMAGENET_MEAN, IMAGENET_STD),
    ]
)

segmentation_transform = transforms.Compose(
    [
        transforms.Resize(
            (SEG_INPUT_SIZE, SEG_INPUT_SIZE),
            interpolation=transforms.InterpolationMode.BILINEAR,
        ),
        transforms.ToTensor(),  # also divides by 255
        transforms.Normalize(IMAGENET_MEAN, IMAGENET_STD),
    ]
)


def _has_transparency(image: Image.Image) -> bool:
    if image.mode in ("RGBA", "LA"):
        return True
    return image.mode == "P" and "transparency" in image.info


def _classifier_rgb(image: Image.Image) -> Image.Image:
    """EXIF transpose, then a transparent background is pasted on white,
    then RGB — the classifier's training-time order."""
    image = ImageOps.exif_transpose(image)
    if _has_transparency(image):
        rgba = image.convert("RGBA")
        background = Image.new("RGBA", rgba.size, (255, 255, 255, 255))
        image = Image.alpha_composite(background, rgba)
    return image.convert("RGB")


def _to_key(raw_name: str) -> str:
    # .get() fallback keeps an unknown future label visible instead of
    # raising; the startup class-list check makes this unreachable today.
    return CLASS_NAME_MAPPING.get(raw_name, raw_name)


def predict_dish_with_top3(image: Image.Image) -> tuple[str, float, list[tuple[str, float]]]:
    """Returns (dish_key, confidence, top3).

    confidence is the top-1 probability of softmax(logits / temperature),
    0-1. dish_key is "other" when the top-1 class is the checkpoint's
    others class OR confidence is below its confidence_threshold.
    top3 is [(key, prob), ...] for the three most likely classes, always
    the model's real top 3 (the "others" class appears as "other").
    """
    model = load_classification_model()
    class_names = get_classification_class_names()
    settings = get_classifier_settings()

    tensor = classification_transform(_classifier_rgb(image)).unsqueeze(0).to(DEVICE)

    with torch.no_grad():
        logits = model(tensor)
        probs = torch.softmax(logits / settings["temperature"], dim=1)[0]

    top_probs, top_idx = probs.topk(3)
    top3 = [
        (_to_key(class_names[idx]), prob)
        for idx, prob in zip(top_idx.tolist(), top_probs.tolist())
    ]

    top1_raw = class_names[top_idx[0].item()]
    confidence = top_probs[0].item()
    if top1_raw == settings["others_class"] or confidence < settings["confidence_threshold"]:
        dish_key = OTHER_DISH_KEY
    else:
        dish_key = _to_key(top1_raw)
    return dish_key, confidence, top3


def predict_dish(image: Image.Image) -> tuple[str, float]:
    """Returns (dish_key, confidence). See predict_dish_with_top3()."""
    dish_key, confidence, _ = predict_dish_with_top3(image)
    return dish_key, confidence


def predict_mask(image: Image.Image) -> np.ndarray:
    """Returns a 256x256 binary mask (1 = food, 0 = background)."""
    model = load_segmentation_model()
    rgb = ImageOps.exif_transpose(image).convert("RGB")
    tensor = segmentation_transform(rgb).unsqueeze(0).to(DEVICE)

    with torch.no_grad():
        logits = model(tensor)
        probs = torch.sigmoid(logits)
        mask_512 = (probs > SEG_THRESHOLD).squeeze().cpu().numpy().astype(np.uint8)

    # Threshold first, then NEAREST downsize, so the result stays binary.
    mask = Image.fromarray(mask_512).resize((SEG_OUTPUT_SIZE, SEG_OUTPUT_SIZE), Image.NEAREST)
    return np.array(mask, dtype=np.uint8)
