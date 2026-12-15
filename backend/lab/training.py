import math
import time
from pathlib import Path
import numpy as np
import torch
from torch import nn
from .physics import SPECS, initial, duration, rhs, scale, reference, energy, heat_rate

torch.set_num_threads(1)
DTYPE = torch.float64


class Network(nn.Module):
    def __init__(self, inputs, outputs, width=32):
        super().__init__()
        self.layers = nn.Sequential(nn.Linear(inputs,width),nn.Tanh(),nn.Linear(width,width),nn.Tanh(),nn.Linear(width,outputs))
        self.double()

    def forward(self, x):
        return self.layers(x)


def tensor(x, grad=False):
    return torch.as_tensor(x, dtype=DTYPE).clone().requires_grad_(grad)


def derivative(y,x):
    return torch.autograd.grad(y,x,torch.ones_like(y),create_graph=True)[0]


def optimize(net, objective, epochs, callback):
    opt = torch.optim.Adam(net.parameters(),lr=.008)
    log = []
    for i in range(epochs):
        opt.zero_grad()
        loss = objective()
        loss.backward()
        opt.step()
        if i % 10 == 0 or i == epochs-1:
            value = float(loss.detach())
            log.append(value)
            callback(i/epochs*.6, value)
    opt = torch.optim.LBFGS(net.parameters(),lr=.8,max_iter=100, history_size=30, tolerance_grad=1e-10,tolerance_change=1e-12,line_search_fn="strong_wolfe")
    def closure():
        opt.zero_grad()
        loss=objective()
        loss.backward()
        return loss
    opt.step(closure)
    value=float(objective().detach())
    log.append(value)
    callback(1.,value)
    return log


def train_ode(model,p,t,epochs,callback):
    horizon = duration(model,p)
    n = 1 if model == "projectile" else math.ceil(horizon/.85)
    edges = np.linspace(0,horizon,n+1)
    y0 = tensor(initial(model,p))
    sc = tensor(scale(model,p))
    output = np.zeros((len(t),len(y0)))
    logs, weights, residuals = [], [], []
    for i in range(n):
        a,b=edges[i:i+2]
        step=b-a
        start=y0.detach().clone()
        net=Network(1,len(start))
        def predict(s):
            return start+s*sc*net(s)
        def residual(s):
            y=predict(s)
            dyds=torch.cat([derivative(y[:,j:j+1],s) for j in range(y.shape[1])],dim=1)
            return (dyds-step*rhs(model,p,y,torch.stack,torch.sin))/sc
        def objective():
            s=tensor(np.linspace(0,1,64)[:,None],True)
            return residual(s).square().mean()
        logs.extend(optimize(net,objective,epochs,lambda q,v: callback((i+q)/n,v)))
        test_s=tensor(np.linspace(.005,.995,99)[:,None],True)
        residuals.append(float(residual(test_s).square().mean().detach()))
        mask=(t>=a)&((t<b) if i<n-1 else (t<=b+1e-10))
        with torch.no_grad():
            output[mask]=predict(tensor((t[mask,None]-a)/step)).numpy()
            y0=predict(tensor([[1.]])).squeeze(0)
        weights.append({"start":start,"scale":sc,"interval":[float(a),float(b)],"state_dict":net.state_dict()})
    return output,logs,weights,float(np.mean(residuals))


def train_heat(p,t,x,epochs,callback,model="heat"):
    net=Network(2,1,40)
    def predict(z):
        return torch.sin(torch.pi*z[:,0:1])*(1+(z[:,1:2] if model=="heat" else z[:,1:2].square())*net(z))
    def residual(z):
        u=predict(z)
        d=derivative(u,z)
        dxx=derivative(d[:,0:1],z)[:,0:1]
        if model=="wave":
            dtt=derivative(d[:,1:2],z)[:,1:2]
            return dtt-(p["duration"]*p["wave_speed"])**2*dxx
        return d[:,1:2]-p["duration"]*heat_rate(p)*dxx
    grid=np.stack(np.meshgrid(np.linspace(0,1,23),np.linspace(0,1,23),indexing="ij"),-1).reshape(-1,2)
    def objective():
        return residual(tensor(grid,True)).square().mean()
    logs=optimize(net,objective,epochs*2,callback)
    eval_grid=np.stack(np.meshgrid(x,t/p["duration"],indexing="xy"),-1).reshape(-1,2)
    with torch.no_grad():
        out=p.get("ambient",0.)+p["amplitude"]*predict(tensor(eval_grid)).numpy().reshape(len(t),len(x))
    validation=np.stack(np.meshgrid(np.linspace(.013,.987,19),np.linspace(.019,.981,19),indexing="ij"),-1).reshape(-1,2)
    return out,logs,[{"state_dict":net.state_dict()}],float(residual(tensor(validation,True)).square().mean().detach())


def train_wave_modal(p,t,x,epochs,callback):
    omega=np.pi*p["wave_speed"]
    count=max(1,math.ceil(t[-1]*omega/.9))
    edges=np.linspace(0,t[-1],count+1)
    y0=tensor([1.,0.])
    coeff=np.zeros(len(t))
    logs,weights,residuals=[],[],[]
    for i in range(count):
        a,b=edges[i:i+2]
        dt=(b-a)*omega
        start=y0.detach().clone()
        net=Network(1,2)
        def predict(s):
            return start+s*net(s)
        def residual(s):
            y=predict(s)
            d=torch.cat([derivative(y[:,j:j+1],s) for j in range(2)],1)
            return d-dt*torch.stack((y[:,1],-y[:,0]),1)
        def objective():
            return residual(tensor(np.linspace(0,1,64)[:,None],True)).square().mean()
        logs.extend(optimize(net,objective,epochs,lambda q,v:callback((i+q)/count,v)))
        residuals.append(float(residual(tensor(np.linspace(.005,.995,99)[:,None],True)).square().mean().detach()))
        mask=(t>=a)&((t<b) if i<count-1 else (t<=b+1e-10))
        with torch.no_grad():
            coeff[mask]=predict(tensor((t[mask,None]-a)/(b-a)))[:,0].numpy()
            y0=predict(tensor([[1.]])).squeeze(0)
        weights.append({"start":start,"interval":[float(a),float(b)],"state_dict":net.state_dict()})
    return p["amplitude"]*coeff[:,None]*np.sin(np.pi*x[None,:]),logs,weights,float(np.mean(residuals))


def run(model,p,epochs=120,seed=42,callback=lambda *a: None,checkpoint=None):
    torch.manual_seed(seed)
    t=np.linspace(0,duration(model,p),241)
    field_model=model in ("heat","wave")
    x=np.linspace(0,1,65) if field_model else None
    started=time.perf_counter()
    if model=="wave":
        pred,logs,weights,residual=train_wave_modal(p,t,x,epochs,callback)
    elif field_model:
        pred,logs,weights,residual=train_heat(p,t,x,epochs,callback,model)
    else:
        pred,logs,weights,residual=train_ode(model,p,t,epochs,callback)
    train_seconds=time.perf_counter()-started
    started=time.perf_counter()
    ref=reference(model,p,t,x)
    reference_seconds=time.perf_counter()-started
    delta=pred-ref
    state_scale=p["amplitude"] if field_model else scale(model,p)
    norm_ref=((ref-p["ambient"]) if model=="heat" else ref)/state_scale
    norm_delta=delta/state_scale
    if not np.isfinite(pred).all():
        raise RuntimeError("Training produced nonfinite predictions")
    metrics={"scaled_rmse":float(np.sqrt(np.mean(norm_delta**2))),"scaled_max_abs":float(np.max(np.abs(norm_delta))),"relative_l2":float(np.linalg.norm(norm_delta)/max(np.linalg.norm(norm_ref),1e-12)),"residual_mse":residual,"train_seconds":train_seconds,"reference_seconds":reference_seconds,"final_loss":logs[-1]}
    if not field_model:
        metrics["rmse_by_state"]=np.sqrt(np.mean(delta**2,axis=0)).tolist()
    else:
        metrics["rmse_by_state"]=[float(np.sqrt(np.mean(delta**2)))]
    if checkpoint:
        Path(checkpoint).parent.mkdir(parents=True,exist_ok=True)
        torch.save({"model":model,"params":p,"seed":seed,"epochs":epochs,"weights":weights}, checkpoint)
    return {"model":model,"params":p,"epochs":epochs,"seed":seed,"t":t.tolist(),"x":x.tolist() if x is not None else [],"reference":ref.tolist(),"pinn":pred.tolist(),"loss":logs,"metrics":metrics,"energy_ref":energy(model,p,ref).tolist(),"energy_pinn":energy(model,p,pred).tolist(),"labels":SPECS[model].labels}
