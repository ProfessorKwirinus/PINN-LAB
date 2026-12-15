import numpy as np
import pytest
from fastapi.testclient import TestClient
from lab.api import app
from empirical.benchmark import get_sample,split
from empirical.spring_model import measurements

@pytest.mark.parametrize('mode',['gap','sparse','tail'])
def test_pendulum_preview_is_exact_visible_split(mode):
    cfg={'mode':mode,'fraction':.2,'seed':29,'seconds':6,'sample':True,'sample_attempt':1}
    r=TestClient(app).post('/empirical/api/preview',json=cfg)
    assert r.status_code==200,r.text
    d=r.json(); df,_=get_sample(1); t=df.time.to_numpy()-df.time.iloc[0]
    train,test=split(t,mode,.2,29)
    assert np.allclose(d['t'],t[train]); assert np.allclose(d['observed'],df.angle.to_numpy()[train]); assert d['held_out']==len(test)
    assert set(d)=={'model','record','length_m','t','observed','available','held_out','window'}

@pytest.mark.parametrize('mode',['gap','sparse','tail'])
def test_spring_preview_is_exact_visible_split(mode):
    r=TestClient(app).post('/insights/spring/preview',json={'mode':mode,'fraction':.2,'seed':29})
    assert r.status_code==200,r.text
    d=r.json(); t,x=measurements(); train,test=split(t,mode,.2,29)
    assert np.allclose(d['t'],t[train]); assert np.allclose(d['observed'],x[train]); assert d['held_out']==len(test)
    assert set(d)=={'model','t','observed','available','held_out','window'}

def test_preview_invalid_window():
    r=TestClient(app).post('/empirical/api/preview',json={'sample':True,'seconds':10})
    assert r.status_code==400
