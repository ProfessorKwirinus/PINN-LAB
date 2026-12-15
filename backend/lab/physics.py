from dataclasses import dataclass
import numpy as np
from scipy.integrate import solve_ivp


@dataclass(frozen=True)
class Spec:
    title: str
    equation: str
    defaults: dict
    limits: dict
    labels: list


SPECS = {
    "projectile": Spec("Projectile motion", "x'' = 0; y'' = -g", {"speed": 10., "angle": 48., "gravity": 9.81, "height": 0.5}, {"speed": [3, 20], "angle": [15, 75], "gravity": [1.62, 15], "height": [.2, 2]}, ["x (m)", "y (m)", "vx (m/s)", "vy (m/s)"]),
    "oscillator": Spec("Damped oscillator", "m x'' + c x' + k x = 0", {"mass": 1., "stiffness": 4., "damping": .35, "amplitude": 1.5, "duration": 6.}, {"mass": [.5, 3], "stiffness": [1, 8], "damping": [0, 1.5], "amplitude": [.3, 2], "duration": [2, 8]}, ["x (m)", "v (m/s)"]),
    "pendulum": Spec("Nonlinear pendulum", "θ'' + (g/L) sin θ = 0", {"length": 2.3, "angle": 55., "gravity": 9.81, "duration": 6.}, {"length": [1, 3], "angle": [10, 85], "gravity": [1.62, 15], "duration": [2, 8]}, ["θ (rad)", "ω (rad/s)"]),
    "heat": Spec("Heat conduction", "T_t = α T_xx", {"diffusivity": 1.1, "amplitude": 65., "ambient": 20., "duration": 2.}, {"diffusivity": [.2, 2.], "amplitude": [20, 100], "ambient": [10, 35], "duration": [.5, 3]}, ["T (°C)"]),
    "drag": Spec("Quadratic drag", "y'=v; m v'=mg−bv|v|", {"mass":1.2,"drag":.06,"gravity":9.81,"initial_speed":0.,"duration":4.}, {"mass":[.5,4],"drag":[.005,.12],"gravity":[1.62,15],"initial_speed":[0,12],"duration":[1,5]}, ["distance (m)","v (m/s)"]),
    "circuit": Spec("RC charging", "RC V'=V_s−V", {"resistance":1.,"capacitance":1.,"voltage":12.,"initial_fraction":.05,"duration":5.}, {"resistance":[.5,2],"capacitance":[.5,2],"voltage":[3,24],"initial_fraction":[0,.8],"duration":[1,8]}, ["V (V)"]),
    "wave": Spec("Standing wave", "u_tt=c²u_xx", {"wave_speed":.8,"amplitude":.7,"duration":5.}, {"wave_speed":[.25,1.5],"amplitude":[.1,1.],"duration":[1,8]}, ["u (m)"]),
    "orbit": Spec("Two-body orbit", "r''=−μr/|r|³", {"radius":2.,"mu":1.,"velocity_ratio":.95,"duration":12.}, {"radius":[1.5,2.5],"mu":[.6,1.4],"velocity_ratio":[.82,1.12],"duration":[2,18]}, ["x (DU)","y (DU)","vx (DU/TU)","vy (DU/TU)"]),
}


def parameters(model, supplied):
    if model not in SPECS:
        raise ValueError("Unknown experiment")
    spec = SPECS[model]
    unknown = set(supplied) - set(spec.defaults)
    if unknown:
        raise ValueError(f"Unknown parameters: {sorted(unknown)}")
    p = {**spec.defaults, **supplied}
    for name, value in p.items():
        lo, hi = spec.limits[name]
        if not isinstance(value, (float, int)) or not np.isfinite(value) or not lo <= value <= hi:
            raise ValueError(f"{name}: expected {lo}–{hi}")
    return {k: float(v) for k, v in p.items()}


def initial(model, p):
    if model == "projectile":
        a = np.radians(p["angle"])
        return np.array([0., p["height"], p["speed"]*np.cos(a), p["speed"]*np.sin(a)])
    if model == "oscillator":
        return np.array([p["amplitude"], 0.])
    if model == "drag":
        return np.array([0.,p["initial_speed"]])
    if model == "circuit":
        return np.array([p["voltage"]*p["initial_fraction"]])
    if model == "orbit":
        return np.array([p["radius"],0.,0.,p["velocity_ratio"]*np.sqrt(p["mu"]/p["radius"])])
    return np.array([np.radians(p["angle"]), 0.])


def duration(model, p):
    if model == "projectile":
        vy = initial(model, p)[3]
        return (vy + np.sqrt(vy**2 + 2*p["gravity"]*p["height"]))/p["gravity"]
    return p["duration"]


def rhs(model, p, y, stack, sin):
    if model == "projectile":
        return stack([y[..., 2], y[..., 3], y[..., 2]*0, y[..., 3]*0-p["gravity"]], -1)
    if model == "oscillator":
        return stack([y[..., 1], -(p["stiffness"]*y[..., 0]+p["damping"]*y[..., 1])/p["mass"]], -1)
    if model == "drag":
        return stack([y[...,1], p["gravity"]-p["drag"]/p["mass"]*y[...,1]*abs(y[...,1])],-1)
    if model == "circuit":
        return (p["voltage"]-y)/(p["resistance"]*p["capacitance"])
    if model == "orbit":
        radius=(y[...,0]**2+y[...,1]**2)**1.5
        return stack([y[...,2],y[...,3],-p["mu"]*y[...,0]/radius,-p["mu"]*y[...,1]/radius],-1)
    return stack([y[..., 1], -p["gravity"]/p["length"]*sin(y[..., 0])], -1)


def scale(model, p):
    if model == "projectile":
        return np.array([max(1., p["speed"]*duration(model,p)), max(1., p["speed"]**2/p["gravity"]), p["speed"], p["speed"]])
    if model == "oscillator":
        return np.array([p["amplitude"], p["amplitude"]*np.sqrt(p["stiffness"]/p["mass"])])
    if model == "drag":
        return np.array([max(1.,p["duration"]*max(p["initial_speed"],np.sqrt(p["mass"]*p["gravity"]/p["drag"]))),max(1.,np.sqrt(p["mass"]*p["gravity"]/p["drag"]))])
    if model == "circuit":
        return np.array([p["voltage"]])
    if model == "orbit":
        return np.array([p["radius"],p["radius"],np.sqrt(p["mu"]/p["radius"]),np.sqrt(p["mu"]/p["radius"])])
    a = np.radians(p["angle"])
    return np.array([a, a*np.sqrt(p["gravity"]/p["length"])])


def reference(model, p, t, x=None):
    if model == "heat":
        return p["ambient"]+p["amplitude"]*np.exp(-heat_rate(p)*np.pi**2*t[:,None])*np.sin(np.pi*x[None,:])
    if model == "wave":
        return p["amplitude"]*np.cos(np.pi*p["wave_speed"]*t[:,None])*np.sin(np.pi*x[None,:])
    sol = solve_ivp(lambda _, y: rhs(model,p,y,np.stack,np.sin), (0.,float(t[-1])), initial(model,p), t_eval=t, method="DOP853", rtol=1e-11, atol=1e-12)
    if not sol.success:
        raise RuntimeError(sol.message)
    return sol.y.T


def heat_rate(p):
    return p["diffusivity"]*1e-4/.03**2


def energy(model,p,y):
    if model == "projectile":
        return .5*(y[:,2]**2+y[:,3]**2)+p["gravity"]*y[:,1]
    if model == "oscillator":
        return .5*p["mass"]*y[:,1]**2+.5*p["stiffness"]*y[:,0]**2
    if model == "pendulum":
        return .5*p["length"]**2*y[:,1]**2+p["gravity"]*p["length"]*(1-np.cos(y[:,0]))
    if model == "drag":
        return .5*y[:,1]**2-p["gravity"]*y[:,0]
    if model == "circuit":
        return .5*p["capacitance"]*1e-3*y[:,0]**2
    if model == "orbit":
        return .5*(y[:,2]**2+y[:,3]**2)-p["mu"]/np.linalg.norm(y[:,:2],axis=1)
    if model == "wave":
        return np.max(np.abs(y),axis=1)
    return np.mean(y-p["ambient"], axis=1)
