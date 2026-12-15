import json
from pathlib import Path
import numpy as np
import pandas as pd
ROOT=Path(__file__).resolve().parents[2]
NATIVE=ROOT/'frontend'/'demo'/'native'

def test_native_empirical_files():
    listing=json.loads((NATIVE/'runs.json').read_text())['runs']
    assert len(listing)==18
    for r in listing:
        run=json.loads((NATIVE/'empirical'/f"{r['id']}.json").read_text())
        original=ROOT/'backend'/'empirical'/'results'/r['id']
        assert run['report']==json.loads((original/'report.json').read_text())
        p=run['predictions']; df=pd.read_csv(original/'predictions.csv')
        assert p['split']==df.split.tolist()
        for key in df.columns.drop('split'):
            np.testing.assert_allclose(p[key],df[key],rtol=1e-13,atol=1e-14)
        mask=np.array(p['split'])!='train'
        for m in run['report']['metrics']:
            y=np.array(p[m['method']+'_angle']); truth=np.array(p['angle_measured_rad'])
            assert abs(np.sqrt(np.mean((y[mask]-truth[mask])**2))-m['rmse_rad'])<1e-8

def test_native_numerical_files():
    catalog=json.loads((NATIVE/'catalog.json').read_text())
    assert len(catalog)==9
    for name in catalog:
        assert (NATIVE/'numerical'/f'{name}.json').read_bytes()==(ROOT/'backend'/'numeric_results'/f'{name}.json').read_bytes()
    r=json.loads((NATIVE/'replication.json').read_text())
    assert len(r['runs'])==18 and len(r['strong_baselines'])==36

def test_no_browser_frontend():
    for p in (ROOT/'frontend'/'scripts').glob('*.gd'):
        assert 'OS.shell_open' not in p.read_text(),p
    assert not (ROOT/'backend'/'home.html').exists()
    from fastapi.testclient import TestClient
    from lab.api import app
    with TestClient(app) as c:
        assert c.get('/').json()['interface']=='Godot'
        for url in ['/insights/','/numerical/','/replication/','/empirical/plotly.js']:
            assert c.get(url).status_code==404
