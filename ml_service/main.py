import hmac
import io
import logging
import os
import time
from contextlib import asynccontextmanager

from fastapi import FastAPI, File, Header, HTTPException, Request, UploadFile
from fastapi.concurrency import run_in_threadpool
from PIL import Image

from services.analyze import analyze_image

logger = logging.getLogger("uvicorn.error")


def warm_up() -> None:
    """Load both models and run them once on a plain grey picture.

    The models used to load on the first photo, which then took longer than
    the backend waits (it gave up with "Could not reach the analysis
    service"). Doing it here, before the server accepts requests, makes the
    first real photo as fast as the rest. ML_WARMUP=0 skips it.
    """
    if os.environ.get("ML_WARMUP", "1") == "0":
        return
    from services.inference import predict_dish_with_top3, predict_mask

    started = time.monotonic()
    image = Image.new("RGB", (256, 256), (128, 128, 128))
    predict_dish_with_top3(image)
    predict_mask(image)
    logger.info("Models loaded and warmed up in %.1fs", time.monotonic() - started)


@asynccontextmanager
async def lifespan(_app: FastAPI):
    await run_in_threadpool(warm_up)
    yield


app = FastAPI(title="NutriX ML Inference Service", lifespan=lifespan)

# Only the Node backend calls this service (POST /api/meals/analyze proxies
# the app's photo here); the app never calls it directly. So there is no
# CORS for browsers, and every /analyze request must come from the backend:
#   - ML_SERVICE_KEY set (production, e.g. Azure): the request must carry the
#     same key in the X-ML-Service-Key header (backend/services/mlServiceClient.js).
#   - not set (a local run): only this computer (localhost) may call it, so a
#     server deployed without the key refuses everyone else.
MAX_UPLOAD_BYTES = 10 * 1024 * 1024  # same limit as the backend's upload
LOCAL_HOSTS = {"127.0.0.1", "::1", "localhost"}


def _check_caller(request: Request, key: str | None) -> None:
    expected = os.environ.get("ML_SERVICE_KEY", "")
    if expected:
        if not key or not hmac.compare_digest(key.encode(), expected.encode()):
            raise HTTPException(status_code=401, detail="Not authorized")
        return
    host = request.client.host if request.client else ""
    if host not in LOCAL_HOSTS:
        raise HTTPException(status_code=401, detail="Not authorized")


@app.get("/")
def health_check():
    return {"status": "ok", "service": "nutrix-ml-service"}


@app.post("/analyze")
async def analyze(
    request: Request,
    file: UploadFile = File(...),
    x_ml_service_key: str | None = Header(default=None),
):
    _check_caller(request, x_ml_service_key)
    if not file.content_type or not file.content_type.startswith("image/"):
        raise HTTPException(status_code=400, detail="File must be an image")

    contents = await file.read(MAX_UPLOAD_BYTES + 1)
    if len(contents) > MAX_UPLOAD_BYTES:
        raise HTTPException(status_code=413, detail="Image is too large (max 10 MB)")
    try:
        image = Image.open(io.BytesIO(contents))
        image.load()
    except Exception:
        raise HTTPException(status_code=400, detail="Could not read image file")

    # The models are CPU heavy: run them on a worker thread so the server
    # still answers Azure's health checks while a photo is analysed.
    return await run_in_threadpool(analyze_image, image)
