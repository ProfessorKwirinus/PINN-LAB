"""Measured spring-mass benchmark. Source: Albin, Bennett, Chand (2026),
DOI 10.5642/codee.QKJJ1808. First 601 published time/vertical pairs; no synthetic targets.
The same train-only split, mass and observations are used for each algorithm.
"""
from pathlib import Path
import hashlib, time
import numpy as np
from scipy.optimize import least_squares
from scipy.integrate import solve_ivp
from scipy.signal import lombscargle
from scipy.interpolate import PchipInterpolator
import torch
from torch import nn
from torch.nn import functional as F
from .benchmark import split

PATH=Path(__file__).parent/'spring/codee_first601.csv'
MASS=.545

def measurements():
    a=np.loadtxt(PATH,delimiter=',',skiprows=1)
    h=2166136261
    for t,x in a:
        for c in f'{round(t*1000)},{round(x*1000000)}\n': h=((h^ord(c))*16777619)&0xffffffff
    if a.shape!=(601,2) or h!=0x263ea4d6: raise ValueError('Spring dataset checksum mismatch')
    return a[:,0],a[:,1]

def run_spring(mode='gap',fraction=.2,epochs=1200,seed=17,weight=1.):
    if mode not in ('gap','sparse','tail') or not .05<=fraction<=.9 or not 1<=epochs<=5000 or not .01<=weight<=100: raise ValueError('Invalid spring settings')
    torch.set_num_threads(1)
    t,x=measurements(); train,test=split(t,mode,fraction,seed); mask=np.ones(len(t),bool); mask[train]=False

    z=x[train]; mean=float(np.mean(z)); sc=max(float(np.std(z)),.001); omega_grid=np.linspace(1.,8.,701)
    w=float(omega_grid[np.argmax(lombscargle(t[train],z-mean,omega_grid,normalize=True))]); T=float(t[-1]);
    def rmse(y,i): return float(np.sqrt(np.mean((np.asarray(y)[i]-x[i])**2)))
    def lin(q):
        A,B,b,f,e=q; return e+np.exp(-b*t)*(A*np.cos(f*t)+B*np.sin(f*t))
    lo=[-1.,-1.,0.,1.,-.6];hi=[1.,1.,1.,8.,.6]
    start=time.perf_counter(); fits=[]
    for f in (w,max(1.01,w-.2),min(7.99,w+.2)):
        p=np.linalg.lstsq(np.c_[np.cos(f*t[train]),np.sin(f*t[train]),np.ones(len(train))],z,rcond=None)[0]
        q=np.clip([p[0],p[1],.05,f,p[2]],np.array(lo)+1e-6,np.array(hi)-1e-6)
        fits.append(least_squares(lambda q:(lin(q)[train]-z)/sc,q,bounds=(lo,hi),max_nfev=180))
    fit=min(fits,key=lambda f:np.dot(f.fun,f.fun)); A,B,b,f,e=fit.x; linear=lin(fit.x); ms_linear=1000*(time.perf_counter()-start)
    linear_params={'mass':MASS,'stiffness':MASS*(f*f+b*b),'damping':2*MASS*b,'quadratic_damping':0.,'equilibrium':e,'amplitude':float(abs(A)),'duration':T}
    def nl(q):
        x0,v0,om,b1,b2,eq=q
        sol=solve_ivp(lambda _,s:[s[1],-om*om*(s[0]-eq)-b1*s[1]-b2*abs(s[1])*s[1]],(0,T),[x0,v0],t_eval=t,rtol=2e-7,atol=2e-9)
        if not sol.success: raise RuntimeError(sol.message)
        return sol.y[0]
    lo2=np.array([-1.,-5.,1.,0.,0.,-.6]); hi2=np.array([1.,5.,8.,3.,12.,.6]); start=time.perf_counter()
    q0=np.clip([A+e,B*f-b*A,np.sqrt(f*f+b*b),2*b,.15,e],lo2+1e-7,hi2-1e-7)
    opt=least_squares(lambda q:(nl(q)[train]-z)/sc,q0,bounds=(lo2,hi2),max_nfev=120,diff_step=1e-4)
    q=opt.x; nonlinear=nl(q); ms_nl=1000*(time.perf_counter()-start)
    nl_params={'mass':MASS,'stiffness':MASS*q[2]**2,'damping':MASS*q[3],'quadratic_damping':MASS*q[4],'equilibrium':q[5],'amplitude':abs(q[0]-q[5]),'duration':T}


    class Model(nn.Module):
        def __init__(self):
            super().__init__(); self.net=nn.Sequential(nn.Linear(1,32),nn.Tanh(),nn.Linear(32,32),nn.Tanh(),nn.Linear(32,3))
            with torch.no_grad(): self.net[-1].weight.mul_(.02); self.net[-1].bias.copy_(torch.tensor([A/sc,B/sc,(e-mean)/sc],dtype=torch.float32))
            self.raw=nn.Parameter(torch.tensor([0.,-2.,-2.,(e-mean)/sc],dtype=torch.float32))
        def forward(self,t):
            a=self.net(2*t/T-1); return a[:,0:1]*torch.cos(f*t)+a[:,1:2]*torch.sin(f*t)+a[:,2:3]
        def coeff(self):
            return (f*(.7+.6*torch.sigmoid(self.raw[0])), F.softplus(self.raw[1]), F.softplus(self.raw[2]),self.raw[3])
    tx=torch.tensor(t[train,None],dtype=torch.float32); yy=torch.tensor((z-mean)[:,None]/sc,dtype=torch.float32)
    grid=torch.linspace(0,T,301,dtype=torch.float32).reshape(-1,1); all_t=torch.tensor(t[:,None],dtype=torch.float32)
    hist={}; preds={}; estimates={}; timings={}
    for name,lam in [('Data-only NN',0.),('PINN inverse',weight)]:
        torch.manual_seed(seed); net=Model(); optimizer=torch.optim.Adam(net.parameters(),lr=.002); start=time.perf_counter(); history=[]
        for k in range(epochs):
            optimizer.zero_grad(); dl=torch.mean((net(tx)-yy)**2); pl=torch.tensor(0.)
            if lam:
                g=grid.detach().clone().requires_grad_(True); y=net(g); v=torch.autograd.grad(y,g,torch.ones_like(y),create_graph=True)[0]; acc=torch.autograd.grad(v,g,torch.ones_like(v),create_graph=True)[0]
                om,b1,b2,eq=net.coeff(); res=(acc+om**2*(y-eq)+b1*v+b2*sc*v.abs()*v)/(f*f);pl=torch.mean(res**2)
            loss=dl+lam*pl;loss.backward();optimizer.step()
            if k%20==0 or k==epochs-1: history.append({'step':k+1,'total':float(loss.detach()),'data':float(dl.detach()),'physics':float(pl.detach())})
        with torch.no_grad(): pred=(mean+sc*net(all_t).numpy().ravel()); om,b1,b2,eq=[float(z) for z in net.coeff()]
        if not np.isfinite(pred).all():raise RuntimeError('Nonfinite neural result')
        timings[name]=1000*(time.perf_counter()-start);preds[name]=pred;hist[name]=history
        estimates[name]={'mass':MASS,'stiffness':MASS*om**2,'damping':MASS*b1,'quadratic_damping':MASS*b2,'equilibrium':mean+sc*eq,'amplitude':abs(pred[0]-mean-sc*eq),'duration':T} if lam else {}
    start=time.perf_counter(); pchip=PchipInterpolator(t[train],z)(t); ms_pchip=1000*(time.perf_counter()-start)
    methods=[]; rows=[]
    for name,pred,par,ms in [('PINN inverse',preds['PINN inverse'],estimates['PINN inverse'],timings['PINN inverse']),('Classical inverse',nonlinear,nl_params,ms_nl),('Calibrated linear formula',linear,linear_params,ms_linear),('Data-only NN',preds['Data-only NN'],{},timings['Data-only NN']),('PCHIP',pchip,{},ms_pchip)]:

        est={k:float(v) for k,v in par.items() if k in ('stiffness','damping','quadratic_damping','equilibrium')}
        methods.append({'name':name,'estimated_parameter':par.get('damping'),'estimated_params':est,'fitted_params':{k:float(v) for k,v in par.items()},'t_dense':t.tolist(),'dense':pred.tolist(),'predicted':pred.tolist()})
        rows.append({'method':name,'estimated_parameter':par.get('damping'),'estimated_params':est,'train_rmse':rmse(pred,train),'holdout_rmse':rmse(pred,test),'full_rmse':None,'time_ms':ms})
    return {'kind':'timeseries','model':'oscillator','origin':'codee laboratory','parameter':'damping','parameter_true':None,'known_params':{'mass':MASS},'unknown_params':['stiffness','damping','quadratic_damping','equilibrium'],'settings':{'seed':seed,'mode':mode,'fraction':fraction,'epochs':epochs,'weight':weight},'dataset':{'source':'https://github.com/nathan-albin/mass-spring-neural-ode/blob/main/data.csv','doi':'10.5642/codee.QKJJ1808','source_blob':'6336dad66b9487f472acf3294513200f4b398101','canonical_fnv32':'263ea4d6','sha256':hashlib.sha256(PATH.read_bytes()).hexdigest(),'rows':601,'published_rows':1494,'mass_kg':MASS},'t':t.tolist(),'observed':x.tolist(),'holdout':mask.tolist(),'methods':methods,'summary':rows,'history':hist,'classical_converged':bool(opt.success),'notes':'Within-record test, 601 observed pairs from one recording; no measured velocities or ground-truth damping. Nonlinear ODE has linear + quadratic damping, calibrated on same visible points. PINN and data-only network share architecture and train-only frequency initialization.'}
