"""OpenCV ellipse-fit plate detection.

Runs on a `size`x`size` resize of the image (same resolution as the
segmentation mask) so the returned ellipse's pixel coordinates line up
directly with the mask for area-ratio math — no separate cm scale needed,
since the weight calculation uses plate-relative pixel ratio, not physical
cm² (see analyze.py).

Replaces the earlier cv2.HoughCircles() approach (2026-08-19) — Hough
looks for actual circles, which only matches a plate shot perfectly
top-down. Any angled/perspective photo makes a round plate look
elliptical, and a circle-only detector has no way to match that. This
version finds contours instead and fits an ellipse to each candidate
(cv2.fitEllipse), which covers both the top-down case (near-circular
ellipse) and angled shots (elongated ellipse) with the same code path.
"""

import math

import cv2
import numpy as np
from PIL import Image

# Heuristic filters for "does this candidate ellipse look like a plate" —
# not tuned against real photos yet, just reasonable starting bounds.
# The detector no longer decides the portion (it reports "plate found" on
# 97% of photos, including close-ups with no plate); analyze.py still runs
# it for plate_detected / food_ratio, which are kept for the report.
_MIN_AREA_FRACTION = 0.08  # plate should cover a meaningful part of the frame
_MAX_AREA_FRACTION = 0.95  # ...but not literally the whole frame
_MAX_CENTER_OFFSET_FRACTION = 0.35  # plate is roughly centered, not a corner artifact
_MIN_ROUNDNESS = 0.4  # minor/major axis ratio — rejects near-degenerate slivers


def detect_plate(image: Image.Image, size: int = 256):
    resized = image.convert("RGB").resize((size, size))
    cv_image = cv2.cvtColor(np.array(resized), cv2.COLOR_RGB2BGR)
    gray = cv2.cvtColor(cv_image, cv2.COLOR_BGR2GRAY)
    blurred = cv2.GaussianBlur(gray, (5, 5), 0)

    # Adaptive threshold (vs. one global cutoff) copes better with uneven
    # lighting across the plate/table boundary than a fixed threshold would.
    thresh = cv2.adaptiveThreshold(
        blurred, 255, cv2.ADAPTIVE_THRESH_GAUSSIAN_C, cv2.THRESH_BINARY, 21, 5
    )

    contours, _ = cv2.findContours(thresh, cv2.RETR_LIST, cv2.CHAIN_APPROX_SIMPLE)

    min_area = (size * size) * _MIN_AREA_FRACTION
    max_area = (size * size) * _MAX_AREA_FRACTION
    max_center_offset = size * _MAX_CENTER_OFFSET_FRACTION

    best_plate = None
    best_area = 0.0

    for contour in contours:
        if len(contour) < 5:  # cv2.fitEllipse's minimum
            continue
        try:
            (cx, cy), (w, h), angle = cv2.fitEllipse(contour)
        except cv2.error:
            continue  # degenerate point set (e.g. collinear) — skip it

        semi_axes = (w / 2, h / 2)
        area = math.pi * semi_axes[0] * semi_axes[1]

        if not (min_area <= area <= max_area):
            continue
        if math.hypot(cx - size / 2, cy - size / 2) > max_center_offset:
            continue
        longer, shorter = max(w, h), min(w, h)
        if longer == 0 or shorter / longer < _MIN_ROUNDNESS:
            continue

        if area > best_area:
            best_area = area
            best_plate = {
                "center": (cx, cy),
                "axes": semi_axes,  # semi-major/semi-minor, paired with `angle`
                "angle": angle,
                "area": area,  # closed-form pi * semi_major * semi_minor
                "size": size,
            }

    return best_plate


def plate_mask(plate: dict) -> np.ndarray:
    mask = np.zeros((plate["size"], plate["size"]), dtype=np.uint8)
    center = tuple(round(c) for c in plate["center"])
    axes = tuple(round(a) for a in plate["axes"])
    cv2.ellipse(mask, center, axes, plate["angle"], 0, 360, 1, thickness=-1)
    return mask
