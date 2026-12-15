import numpy as np
import pytest
from lab import scientific as s
from lab.research import INVERSE

MODELS = ['oscillator','heat','plate','projectile','pendulum','drag','circuit','wave','orbit']

@pytest.mark.parametrize('model', MODELS)
def test_inverse_forward_verification(model):
    spec=s.schema(model)
    p=dict(spec['defaults'])
    unknown='alpha' if model=='plate' else INVERSE[model][0]
    example=s.example(model,p,None,12,.01,2026)
    p.pop(unknown)
    u={'mode':'standard','value':example['sigma'],'k':2}
    result=s.run(model,p,example['observations'],u,starts=1,max_nfev=35)
    assert set(result['estimated_params'])=={unknown}
    assert result['verification']['forward_physics']['holdout']['n']>0
    assert len(result['t_dense'])==241
    assert result['training']['steps']>0
    expected=s.forward(model,result['params'],result['coords'],False)
    np.testing.assert_allclose(result['forward_physics'],expected)
    inside=np.abs(expected-result['observed'])<=2*example['sigma']
    assert inside.tolist()==result['verification']['forward_physics']['inside']
    direct=s.run(model,result['params'],example['observations'],u,inverse=False)
    np.testing.assert_allclose(direct['forward_physics'],expected)
    assert not any(direct['holdout'])

@pytest.mark.parametrize('mode,value,k,expected', [('absolute',.2,2,[.2,.2]),('relative',5,2,[.1,.2]),('resolution',.02,2,[.01,.01]),('standard',.1,3,[.3,.3])])
def test_intervals(mode,value,k,expected):
    np.testing.assert_allclose(s.measurement_interval([-2,4],{'mode':mode,'value':value,'k':k}),expected)

def test_unknown_and_ambiguity():
    e=s.example('circuit',{},None,20,0,2026)
    r=s.run('circuit',{},e['observations'],{'mode':'none'},starts=2,max_nfev=45)
    assert 'resistance' in r['estimated_params'] and 'capacitance' in r['estimated_params']
    assert r['identification']['weak_identifiability']
    assert r['identification']['structural_ambiguities']
    assert r['verification']['pinn']['all']['coverage'] is None

def test_multichannel_and_heldout_not_used():
    model='projectile'; p=dict(s.schema(model)['defaults']); t=np.linspace(0,.9,12)
    coords=np.array([[x,c] for x in t for c in (0,1)])
    obs=np.c_[coords,s.forward(model,p,coords,False)].tolist()
    known={k:v for k,v in p.items() if k not in ('speed','angle')}
    u={'mode':'absolute','value':.01}
    a=s.run(model,known,obs,u,starts=1,max_nfev=40)
    for i,h in enumerate(a['holdout']):
        if h: obs[i][-1]+=1
    b=s.run(model,known,obs,u,starts=1,max_nfev=40)
    np.testing.assert_allclose(list(a['estimated_params'].values()),list(b['estimated_params'].values()),atol=1e-9)
    assert b['verification']['forward_physics']['all']['rmse'] is None
    assert set(b['by_channel'])=={'0','1'}
    assert b['verification']['forward_physics']['holdout']['outside']>0

def test_validation_and_api():
    from fastapi.testclient import TestClient
    from lab.api import app
    c=TestClient(app)
    assert len(c.get('/scientific/models').json())==9
    assert c.post('/scientific/run',json={'model':'orbit'}).status_code==422
    e=c.post('/scientific/example',json={'model':'oscillator','count':12}).json()
    assert e['origin']=='synthetic control'
    r=c.post('/scientific/run',json={'model':'oscillator','params':s.schema('oscillator')['defaults'],'inverse':False})
    assert r.status_code==200,r.text
    assert r.json()['verification']['pinn']['all']['n']==0
    with pytest.raises(ValueError): s.measurement_interval([1],{'mode':'absolute','value':0})

def test_transferred_partition_is_preserved():
    p=dict(s.schema('projectile')['defaults'])
    example=s.example('projectile',p,None,12,.01,2026)
    obs=example['observations'][::-1]
    split=[i%4==1 for i in range(len(obs))]
    direct=s.run('projectile',p,obs,{'mode':'none'},inverse=False,split_override=split)
    assert direct['holdout']==split[::-1]
    p.pop(INVERSE['projectile'][0])
    a=s.run('projectile',p,obs,{'mode':'none'},starts=1,max_nfev=35,split_override=split)
    changed=[r.copy() for r in obs]
    for i,h in enumerate(split):
        if h: changed[i][-1]+=10
    b=s.run('projectile',p,changed,{'mode':'none'},starts=1,max_nfev=35,split_override=split)
    assert a['estimated_params']==b['estimated_params']
    assert a['holdout']==split[::-1]
    with pytest.raises(ValueError): s.run('projectile',p,obs,{'mode':'none'},split_override=[False])
