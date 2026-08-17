"""OpenCV Hough-circle plate detection.

Runs on a `size`x`size` resize of the image (same resolution as the
segmentation mask) so the returned circle's pixel coordinates line up
directly with the mask for area-ratio math — no separate cm scale needed,
since the weight calculation uses plate-relative pixel ratio, not physical
cm² (see analyze.py).
"""

import cv2
import numpy as np
from PIL import Image


def detect_plate(image: Image.Image, size: int = 256):
    resized = image.convert("RGB").resize((size, size))
    cv_image = cv2.cvtColor(np.array(resized), cv2.COLOR_RGB2BGR)
    gray = cv2.cvtColor(cv_image, cv2.COLOR_BGR2GRAY)
    gray = cv2.medianBlur(gray, 5)

    circles = cv2.HoughCircles(
        gray,
        cv2.HOUGH_GRADIENT,
        dp=1,
        minDist=size // 2,
        param1=100,
        param2=40,
        minRadius=size // 4,
        maxRadius=size // 2,
    )

    if circles is None:
        return None

    circles = np.round(circles[0, :]).astype(int)
    x, y, r = max(circles, key=lambda c: c[2])  # largest circle = most likely the plate

    return {"center_x": int(x), "center_y": int(y), "radius": int(r), "size": size}


def plate_mask(plate: dict) -> np.ndarray:
    mask = np.zeros((plate["size"], plate["size"]), dtype=np.uint8)
    cv2.circle(mask, (plate["center_x"], plate["center_y"]), plate["radius"], 1, thickness=-1)
    return mask
