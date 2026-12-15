"""Physics-only parametric PINN for a two-dimensional square thermal plate."""
import time
from pathlib import Path
import numpy as np
import torch
from torch import nn

PATH=Path(__file__).resolve().parents[2]/"surrogates"/"plate2d.pt"


class PlatePINN(nn.Module):
    def __init__(self):
        super().__init__()
        self.net=nn.Sequential(nn.Linear(4,48),nn.Tanh(),nn.Linear(48,48),nn.Tanh(),nn.Linear(48,48),nn.Tanh(),nn.Linear(48,1))

    def forward(self, q):
        x,y,t,a=q.split(1,dim=1)
        u0=torch.sin(torch.pi*x)*torch.sin(torch.pi*y)+.35*torch.sin(2*torch.pi*x)*torch.sin(torch.pi*y)
        features=torch.cat((2*x-1,2*y-1,2*t-1,(a-.09)/.06),dim=1)
        return u0 + t*16*x*(1-x)*y*(1-y)*self.net(features)


def residual(net, q):
    q=q.detach().requires_grad_(True)
    u=net(q)
    grad=torch.autograd.grad(u,q,torch.ones_like(u),create_graph=True)[0]
    dxx=torch.autograd.grad(grad[:,0:1],q,torch.ones_like(u),create_graph=True)[0][:,0:1]
    dyy=torch.autograd.grad(grad[:,1:2],q,torch.ones_like(u),create_graph=True)[0][:,1:2]
    return grad[:,2:3]-q[:,3:4]*(dxx+dyy)


def samples(n,generator):
    q=torch.rand(n,4,generator=generator)
    q[:,3]=.03+.12*q[:,3]
    return q


def train(steps=2200,batch=768,seed=82):
    torch.set_num_threads(2)
    torch.manual_seed(seed)
    gen=torch.Generator().manual_seed(seed+1)
    model=PlatePINN()
    opt=torch.optim.AdamW(model.parameters(),lr=.002)
    sched=torch.optim.lr_scheduler.CosineAnnealingLR(opt,steps,eta_min=.00006)
    losses=[]
    begin=time.perf_counter()
    for i in range(steps):
        opt.zero_grad(set_to_none=True)
        loss=residual(model,samples(batch,gen)).square().mean()
        loss.backward()
        torch.nn.utils.clip_grad_norm_(model.parameters(),10.)
        opt.step()
        sched.step()
        if i%25==0 or i==steps-1:
            losses.append(float(loss.detach()))
        if i%250==0:
            print(i, float(loss.detach()),flush=True)
    validation=float(residual(model,samples(4096,torch.Generator().manual_seed(seed+999))).square().mean().detach())
    meta={"training_points":steps*batch,"steps":steps,"seed":seed,"seconds":time.perf_counter()-begin,"loss":losses,"residual_mse":validation}
    torch.save({"state_dict":model.state_dict(),"metadata":meta},PATH)
    return meta


def evaluate_plate(alpha=.09, amplitude=80., ambient=20., frames=41, resolution=25):
    if not (.03<=alpha<=.15 and 20<=amplitude<=120 and 10<=ambient<=35):
        raise ValueError("Outside trained parameter domain")
    saved=torch.load(PATH,map_location="cpu",weights_only=True)
    net=PlatePINN()
    net.load_state_dict(saved["state_dict"])
    net.eval()
    side=np.linspace(0,1,resolution)
    times=np.linspace(0,1,frames)
    tt,yy,xx=np.meshgrid(times,side,side,indexing="ij")
    q=np.stack([xx,yy,tt,np.full_like(xx,alpha)],axis=-1)
    begin=time.perf_counter()
    with torch.inference_mode():
        pred=net(torch.from_numpy(q.reshape(-1,4)).float()).numpy().reshape(q.shape[:-1])
    elapsed=time.perf_counter()-begin
    exact=np.sin(np.pi*xx)*np.sin(np.pi*yy)*np.exp(-2*np.pi**2*alpha*tt)+.35*np.sin(2*np.pi*xx)*np.sin(np.pi*yy)*np.exp(-5*np.pi**2*alpha*tt)
    delta=pred-exact
    return {"alpha":alpha,"amplitude":amplitude,"ambient":ambient,"t":times.tolist(),"resolution":resolution,
            "pinn":(ambient+amplitude*pred).round(5).tolist(),"reference":(ambient+amplitude*exact).round(5).tolist(),
            "relative_l2":float(np.linalg.norm(delta)/np.linalg.norm(exact)),
            "rmse_c":float(amplitude*np.sqrt(np.mean(delta**2))),"max_error_c":float(amplitude*np.abs(delta).max()),
            "inference_ms":1000*elapsed,"training":saved["metadata"]}


if __name__=="__main__":
    print(train())
