import json
import numpy as np
import pytest
from lab.custom_inverse import run_custom_series, run_custom_plate, plate_value
from lab.physics import parameters
from lab.research import channel_reference
from fastapi.testclient import TestClient
from lab.api import app


def test_missing_oscillator_coefficients_and_ambiguity():
    t=np.linspace(.04,5.7,20)
    p=parameters('oscillator',{'mass':1.25,'stiffness':5.7,'damping':.71,'amplitude':1.3,'duration':6.})
    y=channel_reference('oscillator',p,t,0)
    with pytest.raises(ValueError,match='oscillator_scale_ambiguity'):
        run_custom_series('oscillator',np.c_[t,y],{})
    d=run_custom_series('oscillator',np.c_[t,y],{'mass':1.25})
    assert set(d['unknown_params'])=={'damping','stiffness','amplitude'}
    assert d['parameter_true'] is None and 'dense_reference' not in d
    assert all(r['full_rmse'] is None for r in d['summary'])
    assert abs(d['summary'][0]['estimated_params']['damping']-.71)<.02
    assert abs(d['summary'][1]['estimated_params']['stiffness']-5.7)<1e-5
    assert d['summary'][1]['holdout_rmse']<d['summary'][2]['holdout_rmse']


def test_heat_no_known_temperature_parameters_no_leak():
    t=np.linspace(.04,2.3,24)
    p=parameters('heat',{'diffusivity':1.46,'amplitude':67.,'ambient':21.})
    y=channel_reference('heat',p,t,32)
    d=run_custom_series('heat',np.c_[t,y],{})
    changed=y.copy(); changed[np.arange(len(y))%4==3]+=10
    e=run_custom_series('heat',np.c_[t,changed],{})
    for r,s in zip(d['summary'][:2],e['summary'][:2]):
        assert r['estimated_params']==s['estimated_params']
        assert s['holdout_rmse']>r['holdout_rmse']
    assert set(d['unknown_params'])=={'diffusivity','ambient','amplitude'}
    assert abs(d['summary'][0]['estimated_parameter']-1.46)<.03


def test_custom_plate_no_truth_and_holdout_isolation():
    xyz=np.array([(t,x,y) for t in [.1,.3,.6,.9] for x in [.2,.5,.8] for y in [.2,.5,.8]])
    p={'alpha':.095,'ambient':19.,'amplitude':75.}
    v=plate_value(p,xyz,False)
    d=run_custom_plate(np.c_[xyz,v],{})
    assert 'exact_mid' not in d and d['parameter_true'] is None
    assert set(d['unknown_params'])==set(p)
    assert abs(d['methods'][0]['alpha_estimated']-.095)<.005
    assert d['methods'][1]['holdout_rmse']<1e-6
    assert np.asarray(d['pinn_mid']).shape==(25,25)
    changed=v.copy(); changed[np.arange(len(v))%4==3]+=9
    e=run_custom_plate(np.c_[xyz,changed],{})
    assert e['methods'][0]['estimated_params']==d['methods'][0]['estimated_params']


def test_custom_api_validation():
    with TestClient(app) as c:
        r=c.post('/insights/custom',json={'model':'heat','params':{},'observations':[[0,1],[1,2]]})
        assert r.status_code==422
        r=c.post('/insights/custom',json={'model':'oscillator','params':{},'observations':[[i*.1,1] for i in range(16)]})
        assert r.status_code==422 and r.json()['detail']=='oscillator_scale_ambiguity'
        assert c.get('/health').json()['interface']=='Godot'
