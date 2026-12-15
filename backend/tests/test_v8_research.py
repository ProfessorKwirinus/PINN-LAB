import numpy as np
from fastapi.testclient import TestClient
from lab.numerical_benchmark import compare_numeric,plate_numeric
from lab.physics import SPECS
from empirical.benchmark import get_sample


def test_numerical_all():
    for model in SPECS:
        r=compare_numeric(model,{},frames=41,repeats=1)
        assert r['mode'].startswith('numerical') and len(r['t'])==41
        assert all(v['status']=='ok' and v['median_ms']>=0 and v['l2_percent']>=0 for v in r['methods'])
        assert 'RK45' in r['traces'] and 'Hybrid PINN' in r['traces']
        if model in ('projectile','circuit','heat','wave'):
            assert next(x for x in r['methods'] if x['method']=='Analytic formula')['l2_percent']<1e-6
    r=plate_numeric(resolution=9,frames=11,repeats=1)
    assert np.asarray(r['fields']['Direct PINN']).shape==(11,9,9)
    assert np.max(np.abs(np.asarray(r['fields']['Finite difference FTCS'])[:,0,:]-20))<1e-7


def test_second_record():
    df,meta=get_sample(3);assert len(df)==601 and df.angle.iloc[0]==-.971
    assert meta['source_blob']=='8d588ff89a3807484e85d4ce29005bfbdeb8e4c2'


def test_mount(tmp_path,monkeypatch):
    monkeypatch.setenv('PINN_LAB_DATA',str(tmp_path))
    from lab.api import app
    with TestClient(app) as c:
        for url in ('/','/empirical/','/empirical/api/runs','/evidence','/replication/data','/numerical/saved/circuit'):
            assert c.get(url).status_code==200,url
        assert c.get('/health').json()['version']=='1.0.0'
        assert c.get('/empirical/api/health').json()['module']=='empirical'
        assert c.post('/numerical/benchmark',json={'model':'circuit','frames':41,'repeats':1}).status_code==200
        assert c.post('/numerical/benchmark',json={'model':'plate2d','params':{'alpha':.5}}).status_code==422
        assert c.post('/numerical/benchmark',json={'model':'unknown'}).status_code==422
