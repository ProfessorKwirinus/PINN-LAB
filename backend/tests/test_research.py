import numpy as np
import pytest
from lab.physics import SPECS
from lab.research import compare, inverse, INVERSE
from lab.plate import PlatePINN, evaluate_plate
import torch


@pytest.mark.parametrize("model",list(SPECS))
def test_inverse_recovery(model):
    result=inverse(model,SPECS[model].defaults,noise=.01,seed=2026)
    assert result["parameter"]==INVERSE[model][0]
    assert result["relative_error_percent"] < 2.
    assert result["train_count"]==24
    assert result["holdout_count"]==8
    assert len(result["profile"])==25
    assert np.isfinite(result["holdout_rmse"])


@pytest.mark.parametrize("model",list(SPECS))
def test_comparison(model):
    key,channel=INVERSE[model]
    a,b=SPECS[model].limits[key]
    r=compare(model,SPECS[model].defaults,key,[a,(a+b)/2,b],channel)
    assert len(r["cases"])==3
    assert all(len(c["pinn"])==len(r["t"]) for c in r["cases"])
    assert all(np.isfinite(c["rmse"]) for c in r["cases"])


def test_plate_exact_initial_boundary():
    net=PlatePINN()
    q=torch.tensor([[.3,.5,0.,.09],[0.,.2,.5,.09],[1.,.5,1.,.15],[.2,0.,.8,.03]])
    out=net(q).detach().numpy().ravel()
    expected=np.sin(np.pi*.3)+.35*np.sin(2*np.pi*.3)
    assert abs(out[0]-expected)<1e-6
    assert np.max(np.abs(out[1:]))<1e-6


@pytest.mark.parametrize("alpha",[.03,.09,.15])
def test_plate_accuracy(alpha):
    r=evaluate_plate(alpha,80,20,21,17)
    assert r["relative_l2"]<.035
    assert np.asarray(r["pinn"]).shape==(21,17,17)


def test_invalid_observations():
    with pytest.raises(ValueError):
        inverse("projectile",{},observations=[[1,1],[0,2]])
