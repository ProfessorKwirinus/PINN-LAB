import numpy as np
import pytest
from fastapi.testclient import TestClient
from lab.api import app
from lab.extended_inverse import run,preview,MODELS
from lab.research import INVERSE

CASES={"projectile":{"speed":10.,"angle":48.,"gravity":8.7,"height":.5},"pendulum":{"length":1.55,"angle":55.,"gravity":9.81,"duration":6.},"drag":{"mass":1.2,"drag":.09,"gravity":9.81,"initial_speed":0.,"duration":4.},"circuit":{"resistance":1.55,"capacitance":1.,"voltage":12.,"initial_fraction":.05,"duration":5.},"wave":{"wave_speed":1.1,"amplitude":.7,"duration":5.},"orbit":{"radius":2.,"mu":1.2,"velocity_ratio":.95,"duration":12.}}
@pytest.mark.parametrize('model',MODELS)
def test_new_inverse(model):
    p=CASES[model]; key,ch=INVERSE[model]; d=run(model,p,count=12); q=preview(model,p,count=12)
    mask=np.array(d['holdout']); obs=np.array(d['observed']); assert mask.sum()==3
    assert np.allclose(q['observed'],obs[~mask]); assert key not in d['known_params'] and key not in q['known_params']
    assert d['parameter_true']==p[key]; assert len(d['methods'])==4
    for m,r in zip(d['methods'],d['summary']):
        pred=np.array(m['predicted']); assert np.isfinite(pred).all(); assert np.isclose(r['holdout_rmse'],np.sqrt(np.mean((pred[mask]-obs[mask])**2)))
    for m in d['methods'][:3]:
        state=np.array(m['states']); assert state.shape[0]==241 and np.isfinite(state).all(); assert np.allclose(state[:,ch],m['dense'])
    assert len(d['profile']['x'])==33 and len(d['noise_curve'])==12 and len(d['sensor_curve'])==12
    assert d['bank_sweeps']

@pytest.mark.parametrize('model',list(CASES)+['oscillator','heat','plate'])
def test_preview_api(model):
    r=TestClient(app).post('/insights/preview',json={'model':model,'params':CASES.get(model,{}),'observations':9 if model=='plate' else 12})
    assert r.status_code==200,r.text
    d=r.json(); assert 'methods' not in d and 'parameter_true' not in d and 'summary' not in d
    assert len(d['observed'])>0

def test_custom_no_holdout_leakage():
    model='circuit'; p=CASES[model]; q=run(model,p,count=12); data=np.column_stack([q['t'],q['observed']]); key=INVERSE[model][0]; known={k:v for k,v in p.items() if k!=key}
    a=run(model,known,custom=data); data[np.array(q['holdout']),1]+=3; b=run(model,known,custom=data)
    assert a['parameter_true'] is None and b['parameter_true'] is None
    for x,y in zip(a['methods'][:2],b['methods'][:2]): assert x['estimated_parameter']==pytest.approx(y['estimated_parameter'],abs=1e-8)
    with pytest.raises(ValueError,match='all_other_parameters_required'): run(model,{},custom=data)
