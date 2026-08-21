import io

from fastapi import FastAPI, File, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from PIL import Image

from services.analyze import analyze_image

app = FastAPI(title="NutriX ML Inference Service")

# The Flutter app calls this service directly from the browser (a
# different origin than ml_service's own host:port) — without this, the
# browser blocks the response from ever reaching the Dart code, even
# though the server-side request/response completes normally (visible in
# uvicorn's logs as a plain 200), which otherwise looks like a silent
# hang from the app's perspective. Matches the Node backend's already-
# permissive `cors()` middleware (backend/app.js) — fine for this FYP's
# dev/LAN-only deployment, not a public production API.
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/")
def health_check():
    return {"status": "ok", "service": "nutrix-ml-service"}


@app.post("/analyze")
async def analyze(file: UploadFile = File(...)):
    if not file.content_type or not file.content_type.startswith("image/"):
        raise HTTPException(status_code=400, detail="File must be an image")

    contents = await file.read()
    try:
        image = Image.open(io.BytesIO(contents))
        image.load()
    except Exception:
        raise HTTPException(status_code=400, detail="Could not read image file")

    return analyze_image(image)
