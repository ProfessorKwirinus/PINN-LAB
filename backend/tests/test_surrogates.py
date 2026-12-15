import json
from pathlib import Path
import numpy as np
import pytest
from lab.physics import SPECS,reference,energy
from lab.parametric import evaluate,network,scenarios,validate,ROOT


@pytest.mark.parametrize("model",list(SPECS))
def test_generalization(model):
    p={k:lo+.37*(hi-lo) for k,(lo,hi) in SPECS[model].limits.items()}
    result=evaluate(model,p)
    assert result["training"]["training_points"]>=1_000_000
    assert result["metrics"]["relative_l2"]<.01
    assert np.allclose(result["pinn"][0],result["reference"][0],rtol=1e-6,atol=1e-6)
    assert result["metrics"]["inference_seconds"]<5.
    assert len(list(scenarios(model,8)))==2**len(p)+8


@pytest.mark.parametrize("model",list(SPECS))
def test_checkpoint_reproduction(model):
    expected=json.loads((ROOT/"demo"/f"{model}_surrogate.json").read_text())
    actual=evaluate(model,expected["params"])
    np.testing.assert_allclose(expected["pinn"],actual["pinn"],rtol=1e-5,atol=1e-5)


def test_wave_boundary():
    r=evaluate("wave",SPECS["wave"].defaults)
    assert np.max(np.abs(np.array(r["pinn"])[:,[0,-1]]))<1e-8


def test_orbit_critical():
    p={"radius":1.5,"mu":1.4,"velocity_ratio":.82,"duration":18}
    assert evaluate("orbit",p)["metrics"]["relative_l2"]<.01
