import json
from pathlib import Path
import numpy as np
from empirical.spring_model import measurements, run_spring
from empirical.benchmark import split
from lab.numerical_benchmark import closed_form, adaptive, convergence_rk4
from lab.physics import parameters
ROOT=Path(__file__).resolve().parents[2]

def test_spring_source_and_saved_predictions():
    t,x=measurements()
    assert len(t)==601 and t[0]==0 and t[-1]==20.253
    for key in ('gap','sparse','tail'):
        d=json.loads((ROOT/'frontend/demo/inverse_lab'/f'spring_{key}.json').read_text())
        np.testing.assert_allclose(t,d['t']); np.testing.assert_allclose(x,d['observed'])
        train,test=split(t,key,d['settings']['fraction'],d['settings']['seed'])
        assert np.array_equal(np.where(d['holdout'])[0],test)
        assert np.array_equal(np.where(np.logical_not(d['holdout']))[0],train)
        assert d['parameter_true'] is None and d['known_params']['mass']==.545
        for r,m in zip(d['summary'],d['methods']):
            assert r['method']==m['name']
            y=np.array(m['predicted'])
            assert np.isfinite(y).all()
            np.testing.assert_allclose(r['holdout_rmse'],np.sqrt(np.mean((y[test]-x[test])**2)),rtol=1e-10)
            assert r['full_rmse'] is None

def test_analytic_oscillator_and_rk4_refinement():
    t=np.linspace(0,5,101)
    for damping in (.3,4.,6.):
        p={'mass':1.,'stiffness':4.,'damping':damping,'amplitude':1.2,'duration':5.}
        y=closed_form('oscillator',p,t)
        z,_=adaptive('oscillator',p,t,1e-11)
        np.testing.assert_allclose(y,z,atol=1e-8,rtol=1e-8)
    r=convergence_rk4('oscillator',parameters('oscillator',{}))
    assert len(r)==5 and r[-1]['l2_percent']<r[0]['l2_percent'] and r[-1]['steps']>r[0]['steps']

def test_spring_api():
    from fastapi.testclient import TestClient
    from lab.api import app
    with TestClient(app) as c:
        r=c.post('/insights/spring',json={'mode':'sparse','epochs':1,'seed':17,'fraction':.2})
        assert r.status_code==200,r.text
        assert r.json()['origin']=='codee laboratory'
        assert c.post('/insights/spring',json={'mode':'other'}).status_code==422


def test_plate_grid_convergence():
    from lab.numerical_benchmark import convergence_ftcs
    r=convergence_ftcs(.09)
    assert len(r)==5 and r[-1]['l2_percent']<r[0]['l2_percent']/10
    assert r[-1]['cell_updates']>r[0]['cell_updates']
