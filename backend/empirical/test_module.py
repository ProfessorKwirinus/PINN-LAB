import json
from pathlib import Path
import numpy as np
from fastapi.testclient import TestClient
from .benchmark import get_sample,split,run,ROOT,live_results_root
from .server import app

def test_sample():
    f,m=get_sample();assert len(f)==601;assert f.time.iloc[-1]==6;assert m['sha256']=='1bde8f0397ac7c1f028112b5d41e7f9250d5215e115a56ea9551559058b16c98'
    for mode in ('gap','sparse','tail'):
        a,b=split(f.time.to_numpy(),mode,.2,17);assert len(a)==120 and len(b)==481 and not np.intersect1d(a,b).size and 0 in a

def test_run():
    f,m=get_sample(); r,p=run(f,m,.236,seconds=1,epochs=3,collocation=32)
    assert len(r['metrics'])==8;assert len(p)==101;assert r['counts']['train']+r['counts']['test']==len(p)

    f2=f.copy(); idx=np.where(f2.time.to_numpy()<=1+1e-8)[0];_,held=split(f2.time.to_numpy()[idx],'gap',.2,17);f2.loc[idx[held],'angle']+=10;f2.loc[idx[held],'angular_velocity']-=10
    _,p2=run(f2,m,.236,seconds=1,epochs=3,collocation=32)
    for col in p.columns:
        if col.endswith('_angle') or col.endswith('_omega'):assert np.allclose(p[col],p2[col])
    json.dumps(r,allow_nan=False)

def test_api():
    with TestClient(app) as client:
        assert client.get('/api/health').json()['status']=='ok';assert client.get('/').status_code==200;assert client.get('/plotly.js').status_code==404
        runs=client.get('/api/runs').json();assert len(runs)>=3
        assert client.get('/api/runs/'+runs[0]['id']).status_code==200
        assert client.get('/api/runs/'+runs[0]['id']+'/predictions.csv').status_code==200
        assert client.post('/api/experiment',json={'sample':True,'seconds':7,'epochs':1}).status_code==400
        resp=client.post('/api/experiment',json={'sample':True,'seconds':1,'epochs':2,'collocation':32});assert resp.status_code==200,resp.text

        import shutil
        shutil.rmtree(live_results_root()/resp.json()['id'])
