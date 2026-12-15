import json
import time
import os
from pathlib import Path
from tempfile import TemporaryDirectory
import pytest
from fastapi.testclient import TestClient


@pytest.fixture(scope="module")
def client():
    from lab.api import app,engine,DATA
    with TestClient(app) as c:
        yield c,DATA
    engine.dispose()


def test_validation(client):
    c,_=client
    assert c.get("/health").status_code==200
    assert len(c.get("/models").json())==8
    assert c.post("/train",json={"model":"oscillator","params":{"mass":0}}).status_code==422
    assert c.post("/train",json={"model":"unknown"}).status_code==422
    assert c.get("/experiments/missing").status_code==404


def test_training_and_history(client):
    c,folder=client
    r=c.post("/train",json={"model":"projectile","params":{"angle":42},"epochs":30,"seed":101})
    assert r.status_code==202
    job=r.json()["id"]
    deadline=time.monotonic()+30
    while time.monotonic()<deadline:
        status=c.get("/jobs/"+job).json()
        if status["status"] in ("complete","error"):
            break
        time.sleep(.05)
    assert status["status"]=="complete",status
    r=c.get("/experiments/"+job)
    assert r.status_code==200
    result=r.json()
    assert result["seed"]==101
    assert result["metrics"]["relative_l2"]<.02
    assert (folder/f"{job}.pt").is_file()
    assert c.get("/experiments").json()[0]["id"]==job
    assert (folder/"experiments.sqlite3").is_file()


def test_prediction_and_sweep(client):
    c,folder=client
    assert c.post("/predict",json={"model":"unknown"}).status_code==422
    r=c.post("/predict",json={"model":"orbit","params":{"velocity_ratio":.91},"save":True})
    assert r.status_code==200
    assert r.json()["method"]=="parametric"
    assert r.json()["metrics"]["relative_l2"]<.01
    r=c.post("/sweep",json={"model":"circuit","count":8,"seed":33})
    assert r.status_code==202
    job=r.json()["id"]
    deadline=time.monotonic()+20
    while time.monotonic()<deadline:
        status=c.get("/jobs/"+job).json()
        if status["status"] in ("complete","error"): break
        time.sleep(.05)
    assert status["status"]=="complete",status
    assert status["summary"]["count"]==40
    assert Path(status["summary"]["csv"]).is_file()


def test_parameterized_training(client):
    c,folder=client
    r=c.post("/train-surrogate",json={"model":"circuit","steps":100,"batch":256,"seed":2026})
    assert r.status_code==202
    job=r.json()["id"]
    deadline=time.monotonic()+40
    while time.monotonic()<deadline:
        status=c.get("/jobs/"+job).json()
        if status["status"] in ("complete","error"): break
        time.sleep(.05)
    assert status["status"]=="complete",status
    assert (folder/"surrogates"/"circuit.pt").is_file()
    r=c.get("/experiments/"+job).json()
    assert r["training"]["training_points"]==25600
    assert r["seed"]==2026
    assert c.post("/predict",json={"model":"circuit","params":{"voltage":8}}).json()["seed"]==2026


@pytest.mark.parametrize("model",["projectile","oscillator","pendulum","heat"])
def test_demo_checkpoint(model):
    from verify_checkpoint import verify
    folder=Path(__file__).resolve().parents[2]/"demo"
    result=json.loads((folder/f"{model}.json").read_text())
    assert verify(folder/f"{model}.pt",result)<1e-8
    assert result["metrics"]["relative_l2"]<.01
