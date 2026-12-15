import numpy as np
import pytest

from lab.contacts import evaluate_contacts, clearance, RADIUS, HOOP_X, first_hit


def test_swept_contact_detects_board_at_high_speed():
    h=first_hit(np.array([4.,3.5]),np.array([9.,3.5]))
    assert h[2]=="backboard"
    assert h[1][0]==-1.
    assert 0<h[0]<1


def test_basketball_bounces_and_rests():
    r=evaluate_contacts({})
    for channel in ("pinn","reference"):
        a=np.asarray(r[channel]); events=r["contacts"][channel]
        assert events[0]["object"]=="backboard"
        assert events[0]["incoming_velocity"][0]>0
        assert events[0]["outgoing_velocity"][0]<0
        assert any(e["object"].startswith("rim") for e in events)
        assert sum(e["object"]=="floor" for e in events)>1
        assert np.min(a[:,1])>=RADIUS-1e-5
        assert np.linalg.norm(a[-1,2:])<.01
        for e in events:
            assert np.linalg.norm(e["outgoing_velocity"])<=np.linalg.norm(e["incoming_velocity"])+1e-7
        assert min(map(clearance,a[:,:2]))>-1e-4
    assert r["contacts"]["same_sequence"]
    assert r["metrics"]["contact_time_max_error_s"]<.02
    assert r["metrics"]["position_rmse_m"]<.06


@pytest.mark.parametrize("p",[
    {"speed":20.,"angle":15.,"gravity":15.,"height":.2},
    {"speed":3.,"angle":75.,"gravity":15.,"height":2.},
    {"speed":20.,"angle":75.,"gravity":1.62,"height":2.},
    {"speed":13.,"angle":35.,"gravity":9.81,"height":1.},
])
def test_nonpenetration_and_finiteness(p):
    r=evaluate_contacts(p,frames=241)
    for key in ("pinn","reference"):
        a=np.asarray(r[key]); assert np.all(np.isfinite(a))
        assert min(map(clearance,a[:,:2]))>-1e-4


def test_free_flight_remains_a_separate_model(client=None):
    from fastapi.testclient import TestClient
    from lab.api import app
    c=TestClient(app)
    free=c.post("/predict",json={"model":"projectile","params":{}})
    contact=c.post("/predict",json={"model":"projectile","params":{},"contacts":True})
    assert free.status_code==200 and contact.status_code==200
    assert "contacts" not in free.json() and "contacts" in contact.json()
