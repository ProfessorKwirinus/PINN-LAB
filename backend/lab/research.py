import math
from pathlib import Path
import numpy as np
from scipy.optimize import minimize_scalar
from .physics import SPECS, parameters, duration, reference
from .parametric import network, predict_states

INVERSE = {
    "projectile": ("gravity", 1), "oscillator": ("damping", 0),
    "pendulum": ("length", 0), "heat": ("diffusivity", 32),
    "drag": ("drag", 1), "circuit": ("resistance", 0),
    "wave": ("wave_speed", 32), "orbit": ("mu", 1),
}


def trace(model, p, t, net, channel):
    t = np.asarray(t, dtype=float)
    grid = np.unique(np.r_[0., t])
    y = predict_states(model, p, grid, net)
    if model in ("heat", "wave"):
        y = p["amplitude"] * y[:, 0] * np.sin(np.pi * channel / 64)
        if model == "heat":
            y += p["ambient"]
    else:
        y = y[:, channel]
    return y[np.searchsorted(grid, t)]


def channel_reference(model, p, t, channel):
    t = np.asarray(t, dtype=float)
    grid = np.unique(np.r_[0., t])
    x = np.array([channel / 64]) if model in ("heat", "wave") else None
    y = reference(model, p, grid, x)
    return y[np.searchsorted(grid, t), 0 if x is not None else channel]


def channel_valid(model, channel):
    return 0 <= channel < (65 if model in ("heat", "wave") else len(SPECS[model].labels))


def compare(model, supplied, parameter, values, channel, path=None):
    p = parameters(model, supplied)
    if parameter not in p or parameter == "duration" or not channel_valid(model, channel):
        raise ValueError("Unsupported comparison parameter or channel")
    if not 2 <= len(values) <= 5:
        raise ValueError("Two to five scenarios are required")
    configurations = [parameters(model, {**p, parameter: v}) for v in values]
    t = np.linspace(0, min(duration(model, v) for v in configurations), 121)
    net, _ = network(model, path)
    cases = []
    for v in configurations:
        pred = trace(model, v, t, net, channel)
        ref = channel_reference(model, v, t, channel)
        cases.append({"value": v[parameter], "pinn": pred.tolist(), "reference": ref.tolist(),
                      "rmse": float(np.sqrt(np.mean((pred-ref)**2))),
                      "max_error": float(np.max(np.abs(pred-ref)))})
    return {"model": model, "parameter": parameter, "channel": channel, "t": t.tolist(), "cases": cases}


def inverse(model, supplied, noise=0.01, seed=2026, observations=None, path=None):
    p = parameters(model, supplied)
    key, channel = INVERSE[model]
    lo, hi = SPECS[model].limits[key]
    net, _ = network(model, path)
    truth = None
    if observations is None:
        rng = np.random.default_rng(seed)
        truth = p[key]
        end = min(duration(model, {**p, key: lo}), duration(model, {**p, key: hi}), duration(model,p))
        t = np.linspace(end * .04, end * .95, 32)
        exact = channel_reference(model, p, t, channel)
        sigma = noise * max(float(np.ptp(exact)), float(np.max(np.abs(exact))) * .1, 1e-8)
        obs = exact + rng.normal(0., sigma, t.size)
    else:
        arr = np.asarray(observations, dtype=float)
        if arr.ndim != 2 or arr.shape[1] != 2 or not 8 <= len(arr) <= 512:
            raise ValueError("Provide 8–512 observations as [time, value]")
        t, obs = arr.T
        if not np.isfinite(arr).all() or t[0] < 0 or np.any(np.diff(t) <= 0) or t[-1] > duration(model,p):
            raise ValueError("Observations must be finite, ordered and within the experiment duration")
        sigma = None
    train = np.arange(t.size) % 4 != 3
    if model == "projectile":
        feasible = [v for v in np.linspace(lo, hi, 300) if duration(model,{**p,key:float(v)}) >= t[-1]]
        if not feasible:
            raise ValueError("No feasible gravity value for observation times")
        hi = max(feasible)
    evaluations = {}
    def objective(value):
        value = float(value)
        if value not in evaluations:
            q = {**p, key: value}
            estimate = trace(model,q,t,net,channel)
            evaluations[value] = float(np.mean((estimate[train]-obs[train])**2))
        return evaluations[value]
    grid = np.linspace(lo, hi, 25)
    losses = np.array([objective(v) for v in grid])
    k = int(np.argmin(losses))
    a, b = grid[max(0,k-1)], grid[min(len(grid)-1,k+1)]
    opt = minimize_scalar(objective, bounds=(a,b), method="bounded", options={"xatol":1e-6*max(1.,hi-lo)}) if b>a else None
    estimate = min(evaluations, key=evaluations.get)
    if opt is not None and opt.fun < evaluations[estimate]:
        estimate = float(opt.x)
    pred = trace(model,{**p,key:estimate},t,net,channel)
    rmse = lambda mask: float(np.sqrt(np.mean((pred[mask]-obs[mask])**2)))
    spread = float(np.max(losses)-np.min(losses))
    return {
        "model":model, "parameter":key, "channel":channel, "estimated":estimate,
        "true":truth, "absolute_error":None if truth is None else abs(estimate-truth),
        "relative_error_percent":None if truth is None else 100*abs(estimate-truth)/max(abs(truth),1e-9),
        "train_rmse":rmse(train), "holdout_rmse":rmse(~train), "train_count":int(train.sum()),
        "holdout_count":int((~train).sum()), "noise_sigma":sigma, "t":t.tolist(),
        "observed":obs.tolist(), "predicted":pred.tolist(), "holdout":(~train).tolist(),
        "profile":[[float(v),float(s)] for v,s in zip(grid,losses)],
        "evaluations":len(evaluations), "weak_identifiability":spread < 1e-8*max(float(np.mean(obs**2)),1.),
        "bounds":[lo,hi], "origin":"synthetic independent reference" if observations is None else "user observations",
    }
