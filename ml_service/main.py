import hmac
import io
import os

from fastapi import FastAPI, File, Header, HTTPException, Request, UploadFile
from PIL import Image

from services.analyze import analyze_image

app = FastAPI(title="NutriX ML Inference Service")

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

    return analyze_image(image)
