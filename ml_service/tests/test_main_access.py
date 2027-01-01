"""Who may call POST /analyze: only the backend (main.py, _check_caller).

analyze_image is replaced, so no model is loaded.
"""

import io

import pytest
from fastapi.testclient import TestClient
from PIL import Image

import main


def _png() -> bytes:
    buf = io.BytesIO()
    Image.new("RGB", (8, 8), "white").save(buf, format="PNG")
    return buf.getvalue()


@pytest.fixture(autouse=True)
def fake_analysis(monkeypatch):
    monkeypatch.setattr(main, "analyze_image", lambda image: {"dish": "biryani"})
    monkeypatch.delenv("ML_SERVICE_KEY", raising=False)


def post(client, headers=None, data=None):
    files = {"file": ("photo.png", data if data is not None else _png(), "image/png")}
    return client.post("/analyze", files=files, headers=headers or {})


def test_with_a_key_set_the_right_key_is_needed(monkeypatch):
    monkeypatch.setenv("ML_SERVICE_KEY", "s3cret-key")
    client = TestClient(main.app)
    assert post(client).status_code == 401
    assert post(client, {"X-ML-Service-Key": "wrong"}).status_code == 401
    res = post(client, {"X-ML-Service-Key": "s3cret-key"})
    assert res.status_code == 200
    assert res.json() == {"dish": "biryani"}


def test_without_a_key_only_this_computer_may_call():
    assert post(TestClient(main.app, client=("203.0.113.9", 5000))).status_code == 401
    assert post(TestClient(main.app, client=("127.0.0.1", 5000))).status_code == 200


def test_too_large_image_is_refused():
    client = TestClient(main.app, client=("127.0.0.1", 5000))
    res = post(client, data=b"\0" * (main.MAX_UPLOAD_BYTES + 1))
    assert res.status_code == 413


def test_no_cors_for_browsers():
    client = TestClient(main.app, client=("127.0.0.1", 5000))
    res = client.options("/analyze", headers={"Origin": "https://evil.example", "Access-Control-Request-Method": "POST"})
    assert "access-control-allow-origin" not in res.headers


def test_health_check_is_open():
    assert TestClient(main.app).get("/").json()["status"] == "ok"


def test_warm_up_runs_both_models_once(monkeypatch):
    import services.inference as inference

    calls = []
    monkeypatch.setattr(inference, "predict_dish_with_top3", lambda image: calls.append("dish"))
    monkeypatch.setattr(inference, "predict_mask", lambda image: calls.append("mask"))
    monkeypatch.delenv("ML_WARMUP", raising=False)
    with TestClient(main.app) as client:
        assert client.get("/").status_code == 200
    assert calls == ["dish", "mask"]


def test_warm_up_can_be_skipped(monkeypatch):
    import services.inference as inference

    calls = []
    monkeypatch.setattr(inference, "predict_dish_with_top3", lambda image: calls.append("dish"))
    monkeypatch.setenv("ML_WARMUP", "0")
    with TestClient(main.app):
        pass
    assert calls == []
