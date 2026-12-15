import json
import math
import time
from functools import lru_cache
from itertools import product
from pathlib import Path

import numpy as np
import torch
from torch import nn
from scipy.stats import qmc

from .physics import SPECS, parameters, initial, duration, reference, scale, energy, heat_rate


ROOT = Path(__file__).resolve().parents[2]
WEIGHTS = ROOT / "surrogates"
CONFIG = {
    "projectile": (4, 1, .16),
    "oscillator": (2, 2, .12),
    "pendulum": (2, 1, .12),
    "heat": (1, 1, .16),
    "drag": (2, 1, .055),
    "circuit": (1, 1, .16),
    "wave": (2, 0, .16),
    "orbit": (4, 0, .055),
}
SECOND_ORDER={"oscillator","pendulum","wave","orbit","drag"}


class Flow(nn.Module):
    def __init__(self, model):
        super().__init__()
        self.model = model
        n, p, self.step = CONFIG[model]
        self.layers = nn.Sequential(nn.Linear(n+p+1,48),nn.Tanh(),nn.Linear(48,48),nn.Tanh(),nn.Linear(48,n))

    def correction(self, y, p, h):
        if self.model=="projectile":
            y=y*0
        elif self.model=="drag":
            y=torch.cat((y[:,:1]*0,y[:,1:]),1)
        elif self.model=="orbit":
            r=y[:,:2].norm(dim=1,keepdim=True).clamp_min(.1)
            e=y[:,:2]/r
            t=torch.stack((-e[:,1],e[:,0]),1)
            state=torch.cat((r,r*0,(y[:,2:]*e).sum(1,keepdim=True),(y[:,2:]*t).sum(1,keepdim=True)),1)
            c=self.layers(torch.cat((state,p,h/self.step),dim=-1))
            return torch.cat((c[:,:1]*e+c[:,1:2]*t,c[:,2:3]*e+c[:,3:4]*t),1)
        return self.layers(torch.cat((y,p,h/self.step),dim=-1))

    def forward(self,y,p,h):
        f=field(self.model,y,p)
        if self.model in SECOND_ORDER:
            return y+h*f+.5*h*h*field_derivative(self.model,y,p,f)+h**3*self.correction(y,p,h)
        return y+h*f+h*h*self.correction(y,p,h)


def field(model,y,p):
    if model=="projectile":
        return torch.stack((y[:,2],y[:,3],y[:,2]*0,-p[:,0]),-1)
    if model=="oscillator":
        return torch.stack((y[:,1],-y[:,0]-p[:,0]*y[:,1]),-1)
    if model=="pendulum":
        return torch.stack((y[:,1],-torch.sin(1.6*y[:,0])/1.6),-1)
    if model=="heat":
        return -y
    if model=="drag":
        return torch.stack((y[:,1],1-y[:,1]*y[:,1].abs()),-1)
    if model=="circuit":
        return 1-y
    if model=="wave":
        return torch.stack((y[:,1],-y[:,0]),-1)
    radius=y[:,:2].square().sum(dim=-1,keepdim=True).clamp_min(.09).pow(1.5)
    return torch.cat((y[:,2:],-y[:,:2]/radius),dim=-1)


def field_derivative(model,y,p,f):
    if model=="oscillator":
        return torch.stack((f[:,1],-f[:,0]-p[:,0]*f[:,1]),1)
    if model=="pendulum":
        return torch.stack((f[:,1],-torch.cos(1.6*y[:,0])*f[:,0]),1)
    if model=="wave":
        return torch.stack((f[:,1],-f[:,0]),1)
    if model=="drag":
        return torch.stack((f[:,1],-2*y[:,1].abs()*f[:,1]),1)
    r=y[:,:2]
    v=y[:,2:]
    r2=r.square().sum(1,keepdim=True).clamp_min(.09)
    jerk=-v/r2.pow(1.5)+3*r*(r*v).sum(1,keepdim=True)/r2.pow(2.5)
    return torch.cat((f[:,2:],jerk),1)


def batch(model, n, device, generator):
    d,k,step=CONFIG[model]
    random=lambda count: torch.rand(n,count,device=device,generator=generator)
    y=(random(d)*2-1)
    p=random(k)
    if model=="projectile":
        y[:,:2]*=2
        p=.081+.669*p
    elif model=="oscillator":
        y*=1.3
        p[:,0]*=2.2
        p[:,1]=0
    elif model=="pendulum":
        y*=1.35
        p[:,0]=0
    elif model=="heat":
        y=random(1)
        p[:,0]=0
    elif model=="drag":
        y[:,0]=random(1)[:,0]*3
        y[:,1]=random(1)[:,0]*5.
        p[:,0]=0
    elif model=="circuit":
        y=random(1)
        p[:,0]=0
    elif model=="wave":
        y*=1.15
    else:
        theta=random(1)*2*math.pi
        r=.45+random(1)*1.9
        y[:,:2]=torch.cat((r*theta.cos(),r*theta.sin()),-1)
        y[:,2:]*=2.4
    h=(.18+.82*random(1))*step
    return y,p,h.requires_grad_(True)


def physics_loss(net,y,p,h):
    z=net(y,p,h)
    dz=torch.cat([torch.autograd.grad(z[:,i:i+1],h,torch.ones_like(h),create_graph=True,retain_graph=True)[0] for i in range(z.shape[1])],1)
    residual=(dz-field(net.model,z,p))/(h*h if net.model in SECOND_ORDER else h)
    if net.model=="orbit":
        residual=residual*y[:,:2].norm(dim=1,keepdim=True).clamp_min(.45)**3
    return residual.square().mean()


def fit(model, steps=650, batch_size=2048, seed=42, device="cpu", target=None, callback=lambda *args:None):
    torch.manual_seed(seed)
    generator=torch.Generator(device=device).manual_seed(seed+324)
    model_net=Flow(model).to(device)
    opt=torch.optim.AdamW(model_net.parameters(),lr=.003,weight_decay=1e-7)
    schedule=torch.optim.lr_scheduler.CosineAnnealingLR(opt,steps,eta_min=.00018)
    losses=[]
    start=time.perf_counter()
    for i in range(steps):
        y,p,h=batch(model,batch_size,device,generator)
        opt.zero_grad(set_to_none=True)
        loss=physics_loss(model_net,y,p,h)
        loss.backward()
        torch.nn.utils.clip_grad_norm_(model_net.parameters(),10.)
        opt.step()
        schedule.step()
        if i%20==0 or i==steps-1:
            losses.append(float(loss.detach()))
            callback(i+1,steps,losses[-1])
    validation_generator=torch.Generator(device=device).manual_seed(seed+924731)
    validation=float(physics_loss(model_net,*batch(model,4096,device,validation_generator)).detach())
    metadata={"model":model,"training_points":steps*batch_size,"steps":steps,"batch_size":batch_size,"seed":seed,"seconds":time.perf_counter()-start,"local_residual_mse":validation,"loss":losses,"device":device}
    target=Path(target or WEIGHTS/f"{model}.pt")
    target.parent.mkdir(parents=True,exist_ok=True)
    torch.save({"state_dict":{k:v.detach().cpu() for k,v in model_net.state_dict().items()},"metadata":metadata},target)
    return metadata


def normalize(model,p):
    n,k,_=CONFIG[model]
    features=np.zeros(k,dtype=np.float32)
    if model=="projectile":
        scales=np.array([20.,20.,20.,20.]); unit=1.
        features[0]=p["gravity"]/20.
    elif model=="oscillator":
        unit=np.sqrt(p["stiffness"]/p["mass"]); a=p["amplitude"]
        scales=np.array([a,a*unit])
        features[0]=p["damping"]/p["mass"]/unit
    elif model=="pendulum":
        unit=np.sqrt(p["gravity"]/p["length"]); scales=np.array([1.6,1.6*unit])
    elif model=="heat":
        unit=heat_rate(p)*np.pi**2; scales=np.ones(1)
    elif model=="drag":
        terminal=np.sqrt(p["mass"]*p["gravity"]/p["drag"])
        unit=p["gravity"]/terminal
        scales=np.array([terminal/unit,terminal])
    elif model=="circuit":
        unit=1/(p["resistance"]*p["capacitance"]); scales=np.array([p["voltage"]])
    elif model=="wave":
        unit=np.pi*p["wave_speed"]; scales=np.ones(2)
    else:
        unit=np.sqrt(p["mu"]/p["radius"]**3)
        scales=np.array([p["radius"],p["radius"],p["radius"]*unit,p["radius"]*unit])
    if model=="heat": y0=np.array([1.])
    elif model=="wave": y0=np.array([1.,0.])
    else: y0=initial(model,p)/scales
    return y0,features,unit,scales


@lru_cache(maxsize=16)
def load_network(model,path,modified):
    saved=torch.load(path,map_location="cpu",weights_only=True)
    net=Flow(model)
    net.load_state_dict(saved["state_dict"])
    return net.eval(),saved["metadata"]


def network(model,path=None):
    path=Path(path or WEIGHTS/f"{model}.pt")
    return load_network(model,str(path),path.stat().st_mtime_ns)


def predict_states(model,p,t,net):
    y0,features,unit,scales=normalize(model,p)
    y=torch.tensor(y0[None,:],dtype=torch.float32)
    f=torch.tensor(features[None,:],dtype=torch.float32)
    results=[y0.copy()]
    with torch.inference_mode():
        for dt in np.diff(t)*unit:
            step=net.step
            if model=="orbit":
                radius=float(y[0,:2].norm())
                step=min(step,max(.003,.014*radius**1.5))
            if model=="drag":
                step=min(step,.025/max(1.,float(abs(y[0,1]))))
            pieces=max(1,math.ceil(dt/step))
            h=torch.tensor([[dt/pieces]],dtype=torch.float32)
            for _ in range(pieces):
                y=net(y,f,h)
            results.append(y[0].numpy().copy())
    return np.array(results)*scales


def evaluate(model,p,path=None,frames=241,net_override=None):
    p=parameters(model,p)
    net,meta=network(model,path)
    if net_override is not None:
        net=net_override
    t=np.linspace(0,duration(model,p),frames)
    field_model=model in ("heat","wave")
    x=np.linspace(0,1,65) if field_model else None
    start=time.perf_counter()
    pred=predict_states(model,p,t,net)
    if field_model:
        pred=p["amplitude"]*pred[:,0:1]*np.sin(np.pi*x[None,:])+(p["ambient"] if model=="heat" else 0.)
    infer=time.perf_counter()-start
    start=time.perf_counter()
    ref=reference(model,p,t,x)
    ref_time=time.perf_counter()-start
    sc=p["amplitude"] if field_model else scale(model,p)
    delta=(pred-ref)/sc
    den=(ref-(p["ambient"] if model=="heat" else 0))/sc
    if not np.isfinite(pred).all():
        raise ValueError("Prediction diverged")
    relative=float(np.linalg.norm(delta)/max(np.linalg.norm(den),1e-12))
    metrics={"relative_l2":relative,"scaled_rmse":float(np.sqrt(np.mean(delta**2))),"scaled_max_abs":float(abs(delta).max()),"rmse_by_state":[float(np.sqrt(np.mean((pred-ref)**2)))] if field_model else np.sqrt(np.mean((pred-ref)**2,axis=0)).tolist(),"residual_mse":meta["local_residual_mse"],"train_seconds":meta["seconds"],"reference_seconds":ref_time,"inference_seconds":infer,"final_loss":meta["loss"][-1]}
    return {"model":model,"params":p,"epochs":meta["steps"],"seed":meta["seed"],"t":t.tolist(),"x":x.tolist() if x is not None else [],"reference":ref.tolist(),"pinn":pred.tolist(),"loss":meta["loss"],"metrics":metrics,"energy_ref":energy(model,p,ref).tolist(),"energy_pinn":energy(model,p,pred).tolist(),"labels":SPECS[model].labels,"method":"parametric","training":{k:v for k,v in meta.items() if k!="loss"}}


def scenarios(model,count=32,seed=2026):
    spec=SPECS[model]
    names=list(spec.defaults)
    samples=qmc.LatinHypercube(len(names),seed=seed).random(count)
    lo=np.array([spec.limits[k][0] for k in names])
    hi=np.array([spec.limits[k][1] for k in names])
    for s in [*map(np.array,product((0.,1.),repeat=len(names))),*samples]:
        yield dict(zip(names,(lo+s*(hi-lo)).tolist()))


def validate(model,count=32,seed=2026,path=None):
    rows=[]
    for i,p in enumerate(scenarios(model,count,seed)):
        result=evaluate(model,p,path,frames=121)
        rows.append({"case":i,"critical":i<2**len(SPECS[model].defaults),"params":p,"relative_l2_percent":100*result["metrics"]["relative_l2"],"inference_seconds":result["metrics"]["inference_seconds"],"reference_seconds":result["metrics"]["reference_seconds"]})
    return rows
