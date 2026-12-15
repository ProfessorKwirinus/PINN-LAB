import pytest
from lab.replay import evaluate


def test_replay_preserves_holdout_and_excludes_extrapolation():
    trace={'t':[0,1,2],'pinn':[[0,0],[1,2],[2,4]]}
    exp={'coords':[[.5,1],[1,1],[3,1],[1,0]],'observed':[1.02,2.4,6,1],'holdout':[False,True,True,False]}
    r=evaluate('projectile',trace,exp,{'mode':'absolute','value':.1})
    assert r['predicted']==[1,2,None,1]
    assert r['inside']==[True,False,None,True]
    assert r['groups']['1']['metrics']['holdout']['n']==1
    assert r['groups']['1']['metrics']['holdout']['coverage']==0
    assert r['excluded']==1


def test_plate_spatial_and_time_interpolation():
    trace={'t':[0,1],'pinn':[[[0,2],[4,6]],[[2,4],[6,8]]]}
    r=evaluate('plate',trace,{'coords':[[.5,.25,.75]],'observed':[4.5],'holdout':[True]},{'mode':'resolution','value':.02})
    assert r['predicted']==[4.5]
    assert r['inside']==[True]


def test_no_uncertainty():
    r=evaluate('circuit',{'t':[0,1],'pinn':[[0],[1]]},{'coords':[[.5,0]],'observed':[.5]},{'mode':'none'})
    assert r['interval'] is None and r['inside']==[None]
    assert r['groups']['0']['metrics']['all']['coverage'] is None


def test_invalid_channel():
    with pytest.raises(ValueError):
        evaluate('circuit',{'t':[0,1],'pinn':[[0],[1]]},{'coords':[[.5,2]],'observed':[.5]},{'mode':'none'})


@pytest.mark.parametrize('model',['projectile','oscillator','pendulum','drag','heat','wave','circuit','orbit','plate'])
def test_packaged_simulation_replay(model):
    import json
    from pathlib import Path
    root=Path(__file__).resolve().parents[2]
    trace=json.loads((root/'frontend'/'demo'/('plate2d.json' if model=='plate' else model+'_surrogate.json')).read_text())
    indices=[0, len(trace['t'])//2, len(trace['t'])-1]
    if model=='plate':
        k=len(trace['pinn'][0])//2
        coords=[[trace['t'][i],.5,.5] for i in indices]
        y=[trace['pinn'][i][k][k] for i in indices]
    else:
        ch=32 if model in ['heat','wave'] else 0
        coords=[[trace['t'][i],ch] for i in indices]
        y=[trace['pinn'][i][ch] for i in indices]
    exp={'coords':coords,'observed':y,'holdout':[False,True,False]}
    r=evaluate(model,trace,exp,{'mode':'absolute','value':1e-8})
    assert r['inside']==[True]*3
    assert r['excluded']==0
    assert next(iter(r['groups'].values()))['metrics']['holdout']['n']==1


def test_contact_trace_and_api():
    from fastapi.testclient import TestClient
    from lab.api import app
    from pathlib import Path
    import json
    d=json.loads((Path(__file__).resolve().parents[2]/'frontend'/'demo'/'projectile_contacts.json').read_text())
    i=len(d['t'])//2
    payload={'model':'projectile','trace':{'t':d['t'],'pinn':d['pinn']},'experiment':{'coords':[[d['t'][i],1]],'observed':[d['pinn'][i][1]],'holdout':[True]},'uncertainty':{'mode':'absolute','value':.001}}
    response=TestClient(app).post('/scientific/replay',json=payload)
    assert response.status_code==200,response.text
    assert response.json()['inside']==[True]
    payload['uncertainty']={'mode':'absolute','value':0}
    assert TestClient(app).post('/scientific/replay',json=payload).status_code==422
