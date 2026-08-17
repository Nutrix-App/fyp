from fastapi import FastAPI

app = FastAPI(title="NutriX ML Inference Service")


@app.get("/")
def health_check():
    return {"status": "ok", "service": "nutrix-ml-service"}
