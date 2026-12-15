import numpy as np
import pytest
from lab.extended_inverse import run
from lab.physics import reference
from lab.research import INVERSE

@pytest.mark.parametrize('model,truth,known',[
 ('pendulum',{'length':1.6,'angle':42.,'gravity':9.81,'duration':3.}, {'gravity':9.81}),
 ('drag',{'mass':1.2,'gravity':9.81,'drag':.08,'initial_speed':2.5,'duration':2.}, {'mass':1.2,'gravity':9.81}),
 ('circuit',{'resistance':1.35,'capacitance':1.,'voltage':11.,'initial_fraction':.18,'duration':4.}, {'capacitance':1.}),
 ('wave',{'wave_speed':.85,'amplitude':.6,'duration':3.}, {}),
])
def test_joint_estimation(model,truth,known):
    t=np.linspace(0,truth['duration'],32); key,ch=INVERSE[model]
    states=reference(model,truth,t,np.linspace(0,1,65) if model=='wave' else None)
    data=np.c_[t,states[:,ch]]; result=run(model,known,custom=data)
    assert result['parameter_true'] is None and key in result['unknown_params']
    assert len(result['unknown_params'])>=2
    for row in result['summary'][:2]:
        assert np.isfinite(row['jacobian_ratio']) and isinstance(row['weak_identifiability'],bool)
        for k,v in row['estimated_params'].items(): assert v==pytest.approx(truth[k],rel=.03,abs=.015)
    assert result['summary'][1]['holdout_rmse']<1e-4
    if model=='circuit':
        data[np.array(result['holdout']),1]+=10
        changed=run(model,known,custom=data)
        for a,b in zip(result['summary'][:2],changed['summary'][:2]):
            assert a['estimated_params']==pytest.approx(b['estimated_params'],abs=1e-8)

def test_confounded_parameters_refused():
    t=np.linspace(0,2,16); data=np.c_[t,1+t]
    for model,known in [('pendulum',{}),('drag',{'gravity':9.81}),('circuit',{}),('projectile',{'speed':10.}),('orbit',{'radius':2.})]:
        with pytest.raises(ValueError,match='all_other_parameters_required'):
            run(model,known,custom=data)
