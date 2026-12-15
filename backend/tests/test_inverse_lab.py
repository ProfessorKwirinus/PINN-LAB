import json
from pathlib import Path
import numpy as np
from lab.insight import _sample_field, _sensor_layout
from fastapi.testclient import TestClient

ROOT=Path(__file__).resolve().parents[2]

def test_sensor_pairs():
    side=np.linspace(0,1,21)
    field=np.arange(15*21*21).reshape(15,21,21).astype(float)
    points=side[np.abs(side[None,None,:]-_sensor_layout(9)[:,:,None]).argmin(axis=2)]
    obs,sigma=_sample_field(field,side,points,np.array([1,3]),0,np.random.default_rng(5))
    assert obs.shape==(2,9) and sigma==0
    for j,(x,y) in enumerate(points):
        assert obs[0,j]==field[1,np.searchsorted(side,y),np.searchsorted(side,x)]

def test_inverse_demos():
    for model in ('oscillator','heat','plate'):
        d=json.loads((ROOT/'frontend'/'demo'/'inverse_lab'/f'{model}.json').read_text())
        assert d['sensor_curve'] and d['noise_curve']
        if model=='plate':
            assert len(d['sensor_xy'])==9 and np.asarray(d['pinn_mid']).shape==(21,21)
            assert np.asarray(d['observed']).shape==(10,9)
            assert all(m['time_ms']>0 for m in d['methods'])
        else:
            assert len(d['summary'])==4 and sum(d['holdout'])==4
            assert all(m['holdout_rmse']>=0 for m in d['summary'])

def test_insights_routes():
    from lab.api import app
    with TestClient(app) as c:
        assert c.get('/health').json()['version']=='1.0.0'
        assert c.get('/insights/').status_code==404
        assert c.post('/insights/timeseries',json={'model':'unknown'}).status_code==422
