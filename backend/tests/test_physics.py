import numpy as np
import pytest
from lab.physics import SPECS, parameters, reference, duration, energy
from lab.training import run


def test_projectile_reference():
    p=SPECS["projectile"].defaults
    t=np.linspace(0,duration("projectile",p),101)
    r=reference("projectile",p,t)
    assert abs(r[-1,1])<1e-8
    assert np.ptp(energy("projectile",p,r))<1e-8


def test_oscillator_energy():
    p=SPECS["oscillator"].defaults
    r=reference("oscillator",p,np.linspace(0,6,101))
    assert np.max(np.diff(energy("oscillator",p,r)))<1e-8


def test_pendulum_energy():
    p=SPECS["pendulum"].defaults
    r=reference("pendulum",p,np.linspace(0,6,101))
    assert np.ptp(energy("pendulum",p,r))<1e-7


def test_heat_conditions():
    p=SPECS["heat"].defaults
    r=reference("heat",p,np.linspace(0,2,101),np.linspace(0,1,65))
    assert np.allclose(r[:,[0,-1]],p["ambient"])
    assert np.all(np.diff(r[:,32])<=0)


def test_invalid_parameters():
    with pytest.raises(ValueError):
        parameters("pendulum",{"length":0})


def test_real_training():
    r=run("projectile",SPECS["projectile"].defaults,30)
    assert r["metrics"]["relative_l2"]<.015
    assert len(r["loss"])>1
    assert np.allclose(r["reference"][0],r["pinn"][0])
