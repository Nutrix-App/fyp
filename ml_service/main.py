import io

from fastapi import FastAPI, File, HTTPException, UploadFile
from PIL import Image

from services.analyze import analyze_image

app = FastAPI(title="NutriX ML Inference Service")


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
