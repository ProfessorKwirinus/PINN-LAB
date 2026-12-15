"""Measured pendulum reconstruction and inverse identification. No generated target data."""
from pathlib import Path
import argparse, hashlib, io, json, time, urllib.request, platform, os
import numpy as np
import pandas as pd
import scipy
from scipy.integrate import solve_ivp
from scipy.optimize import least_squares
from scipy.interpolate import PchipInterpolator
import torch
from torch import nn

ROOT=Path(__file__).resolve().parent
DATA=ROOT/'data'
LENGTHS=[.236,.330,.426,.518,.607]
SOURCE='https://github.com/EnzeXu/Damped_Pendulum_Dataset'
RAW='https://raw.githubusercontent.com/EnzeXu/Damped_Pendulum_Dataset/main/cleaned_data/'
G=9.81

def series_name(length,condition,attempt):
    if length not in range(1,6) or condition not in range(1,4) or attempt not in range(1,4): raise ValueError('Invalid recording ID')
    return f'len{length}_cond{condition}_{attempt}.csv'

def get_record(length,condition,attempt,download=True):
    name=series_name(length,condition,attempt); p=DATA/name
    if not p.exists():
        if not download: raise FileNotFoundError(p)
        DATA.mkdir(exist_ok=True)
        with urllib.request.urlopen(RAW+name,timeout=25) as r: raw=r.read(2_000_000)
        read_record(raw,strict=True)
        p.write_bytes(raw)
    raw=p.read_bytes(); df=read_record(raw,strict=True)
    return df,{'record':name,'source':RAW+name,'sha256':hashlib.sha256(raw).hexdigest(),'rows':len(df),'origin':'published dataset; cached file hash recorded, not a publisher signature'}

def read_record(raw,strict=False):
    df=pd.read_csv(io.BytesIO(raw)); cols=['time','angle','angular_velocity']
    if any(c not in df for c in cols): raise ValueError('Expected time,angle,angular_velocity (s,rad,rad/s)')
    df=df[cols].apply(pd.to_numeric,errors='raise')
    if len(df)<30 or not np.isfinite(df.to_numpy()).all() or not (np.diff(df.time)>0).all(): raise ValueError('Invalid or nonmonotonic samples')
    if strict and (len(df)!=6000 or not np.allclose(np.diff(df.time),.01,atol=1e-6)): raise ValueError('Published recording should contain 6000 samples at 100 Hz')
    return df

def get_sample(attempt=1):
    if attempt not in (1,3): raise ValueError('Bundled fragments available for repeats 1 and 3')
    name=f'len1_cond1_{attempt}'
    blobs={1:'0c5df15bb1f266e4002f648fed8920c75177c9a5',3:'8d588ff89a3807484e85d4ce29005bfbdeb8e4c2'}
    hashes={1:'1bde8f0397ac7c1f028112b5d41e7f9250d5215e115a56ea9551559058b16c98',3:'8eb1af8af7337cda218427d356b5dac8521eb1973cd309ad2e0a5cdd608c3e8c'}
    p=ROOT/'sample'/f'{name}_first_601.csv'; raw=p.read_bytes(); digest=hashlib.sha256(raw).hexdigest()
    if digest!=hashes[attempt]: raise ValueError('Bundled sample checksum mismatch')
    df=read_record(raw)
    return df,{'record':p.name,'source':RAW+name+'.csv','source_blob':blobs[attempt],'sha256':digest,'rows':len(df),'origin':'first 601 published samples; original source blob and verified transport checksum recorded; one recording only'}

def split(t,mode,fraction,seed):
    n=len(t); rng=np.random.default_rng(seed); k=max(6,min(n-5,round(n*fraction)))
    if mode=='sparse':
        train=np.sort(np.r_[0,n-1,rng.choice(np.arange(1,n-1),k-2,replace=False)])
    elif mode=='gap':
        left=k//2; train=np.r_[np.arange(left),np.arange(n-(k-left),n)]
    elif mode=='tail': train=np.arange(k)
    else: raise ValueError('Unknown split')
    test=np.setdiff1d(np.arange(n),train)
    return train,test

def solve(t,initial,L,b,c):
    def rhs(_,q):
        a,w=q; return [w,-G/L*np.sin(a)-b*w-c*abs(w)*w]
    r=solve_ivp(rhs,(0,float(t[-1])),initial,t_eval=t,rtol=1e-9,atol=1e-11,method='DOP853')
    if not r.success: raise RuntimeError(r.message)
    return r.y.T

class Net(nn.Module):
    def __init__(self,L,duration):
        super().__init__(); self.freq=float(np.sqrt(G/L)); self.duration=float(duration)
        self.layers=nn.Sequential(nn.Linear(9,48),nn.Tanh(),nn.Linear(48,48),nn.Tanh(),nn.Linear(48,1))
        self.raw_b=nn.Parameter(torch.tensor(-2.,dtype=torch.float64)); self.raw_c=nn.Parameter(torch.tensor(-4.,dtype=torch.float64))
    def forward(self,t):
        phase=t*self.freq*torch.arange(1,5,dtype=t.dtype,device=t.device)[None,:]
        return self.layers(torch.cat([2*t/self.duration-1,torch.sin(phase),torch.cos(phase)],dim=1))
    def coefficients(self): return torch.nn.functional.softplus(self.raw_b),torch.nn.functional.softplus(self.raw_c)

def deriv(net,t):
    t=t.detach().clone().requires_grad_(True); a=net(t)
    w=torch.autograd.grad(a,t,torch.ones_like(a),create_graph=True)[0]
    dw=torch.autograd.grad(w,t,torch.ones_like(w),create_graph=True)[0]
    return a,w,dw

def neural(t,y,idx,initial,L,epochs,seed,weight,lr,collocation):
    torch.manual_seed(seed); torch.set_num_threads(1)
    net=Net(L,t[-1]).double(); opt=torch.optim.Adam(net.parameters(),lr=lr)
    def T(x): return torch.as_tensor(x,dtype=torch.float64).reshape(-1,1)
    tx=T(t[idx]); ty=T(y[idx]); t0=T([0.]); tc=T(np.linspace(0,t[-1],collocation))
    scale=max(float(np.max(np.abs(y[idx]))),.1); omega=np.sqrt(G/L)
    history=[]; start=time.perf_counter()
    for i in range(epochs):
        opt.zero_grad(); a0,w0,_=deriv(net,t0)
        ld=((net(tx)-ty)/scale).square().mean(); li=((a0-initial[0])/scale).square().mean()+((w0-initial[1])/(scale*omega)).square().mean()
        b,c=net.coefficients()
        if weight:
            a,w,dw=deriv(net,tc); lp=((dw+G/L*torch.sin(a)+b*w+c*w.abs()*w)/(scale*omega**2)).square().mean()
        else: lp=torch.zeros((),dtype=torch.float64)
        loss=ld+li+weight*lp
        if not torch.isfinite(loss): raise RuntimeError('Non-finite loss')
        loss.backward(); opt.step()
        if i==0 or (i+1)%max(1,epochs//150)==0 or i==epochs-1:
            history.append({'step':i+1,'data':float(ld.detach()),'initial':float(li.detach()),'physics':float(lp.detach()) if weight else None,'total':float(loss.detach()),'b':float(b.detach()) if weight else None,'c':float(c.detach()) if weight else None})
    fit_s=time.perf_counter()-start
    start=time.perf_counter(); a,w,dw=deriv(net,T(t)); pred=np.column_stack([a.detach().numpy().ravel(),w.detach().numpy().ravel()]); infer_s=time.perf_counter()-start
    b,c=[float(v.detach()) for v in net.coefficients()]
    return pred,dw.detach().numpy().ravel(),(b,c) if weight else None,history,fit_s,infer_s

def run(df,meta,L,seconds=6,start_s=0,mode='gap',fraction=.2,epochs=1000,seed=17,weight=1.,lr=.002,collocation=256):
    if not (.1<=L<=2 and .05<=fraction<=.9 and 0<weight<=100 and 1<=epochs<=10000 and .00001<=lr<=.02 and 32<=collocation<=2048 and 0<=seed<2**31 and 0<=start_s<60 and 0<seconds<=20): raise ValueError('Parameters outside allowed ranges')
    sub=df[(df.time>=start_s-1e-8)&(df.time<=start_s+seconds+1e-8)].copy()
    if start_s+seconds>float(df.time.iloc[-1])+1e-6: raise ValueError('Requested window extends past recording')
    if len(sub)<30: raise ValueError('Window must contain at least 30 measurements')
    t=sub.time.to_numpy()-sub.time.iloc[0]; y=sub.angle.to_numpy(); wobs=sub.angular_velocity.to_numpy(); initial=(y[0],wobs[0]); train,test=split(t,mode,fraction,seed)
    values={}; costs={}; coef={}; histories={}; acceleration={}
    def record(name,pred,fit_s,infer_s,bc=None,acc=None):
        if not np.isfinite(pred).all(): raise RuntimeError(f'Nonfinite prediction: {name}')
        values[name]=pred; costs[name]=(fit_s,infer_s); coef[name]=bc; acceleration[name]=acc
    q=time.perf_counter(); om=np.sqrt(G/L); a0,w0=initial; ana=np.column_stack([a0*np.cos(om*t)+w0/om*np.sin(om*t),-a0*om*np.sin(om*t)+w0*np.cos(om*t)]); record('Small-angle formula',ana,0,time.perf_counter()-q)
    q=time.perf_counter(); ideal=solve(t,initial,L,0,0); record('Ideal ODE',ideal,0,time.perf_counter()-q,(0,0))


    scale=max(float(np.max(np.abs(y[train]))),.1); omega=np.sqrt(G/L)
    def objective(z):
        p=solve(t,(z[2],z[3]),L,z[0],z[1]); return np.r_[(p[train,0]-y[train])/(scale*np.sqrt(len(train))), (z[2]-initial[0])/scale, (z[3]-initial[1])/(scale*omega)]
    q=time.perf_counter(); bounds=([0,0,-np.inf,-np.inf],[10,5,np.inf,np.inf]); fitted=least_squares(objective,x0=[.1,.01,*initial],bounds=bounds,max_nfev=100); ft=time.perf_counter()-q
    q=time.perf_counter(); p=solve(t,tuple(fitted.x[2:]),L,*fitted.x[:2]); record('Calibrated ODE',p,ft,time.perf_counter()-q,tuple(fitted.x[:2]))

    def effective_residual(z):
        pred=solve(t,tuple(z[3:]),z[2],z[0],z[1]); return np.r_[(pred[train,0]-y[train])/(scale*np.sqrt(len(train))), (z[3]-initial[0])/scale, (z[4]-initial[1])/(scale*omega)]
    q=time.perf_counter(); effective=least_squares(effective_residual,[.1,.01,L,*initial],bounds=([0,0,.8*L,-np.inf,-np.inf],[10,5,1.2*L,np.inf,np.inf]),max_nfev=150); ft=time.perf_counter()-q
    q=time.perf_counter(); pred_eff=solve(t,tuple(effective.x[3:]),effective.x[2],effective.x[0],effective.x[1]); record('ODE + effective length',pred_eff,ft,time.perf_counter()-q,tuple(effective.x[:2]))

    q=time.perf_counter(); freq=omega*np.arange(1,5); phase=t[:,None]*freq
    X=np.column_stack((np.ones_like(t),2*t/t[-1]-1,np.sin(phase),np.cos(phase)))
    DX=np.column_stack((np.zeros_like(t),np.full_like(t,2/t[-1]),np.cos(phase)*freq,-np.sin(phase)*freq))
    DDX=np.column_stack((np.zeros_like(t),np.zeros_like(t),-np.sin(phase)*freq**2,-np.cos(phase)*freq**2))
    A=np.vstack([X[train]/(scale*np.sqrt(len(train))),X[0]/scale,DX[0]/(scale*omega),np.eye(X.shape[1])*np.sqrt(1e-6)])
    B=np.r_[y[train]/(scale*np.sqrt(len(train))),initial[0]/scale,initial[1]/(scale*omega),np.zeros(X.shape[1])]
    beta=np.linalg.lstsq(A,B,rcond=None)[0]; ft=time.perf_counter()-q
    q=time.perf_counter(); record('Fourier ridge',np.column_stack((X@beta,DX@beta)),ft,time.perf_counter()-q,acc=DDX@beta)
    q=time.perf_counter(); spline=PchipInterpolator(t[train],y[train],extrapolate=True); ft=time.perf_counter()-q; q=time.perf_counter(); p=np.column_stack([spline(t),spline.derivative()(t)]); record('PCHIP',p,ft,time.perf_counter()-q)
    for name,lam in [('Data-only NN',0.),('PINN',weight)]:
        p,dd,bc,h,ft,it=neural(t,y,train,initial,L,epochs,seed,lam,lr,collocation)
        record(name,p,ft,it,bc,dd); histories[name]=h
    rows=[]; predframe=pd.DataFrame({'t_s':t,'angle_measured_rad':y,'omega_measured_rad_s':wobs,'split':np.where(np.isin(np.arange(len(t)),train),'train','test')})
    for name,p in values.items():
        e=p[test,0]-y[test]; b,c=coef[name] or (0,0); a=p[:,0]; w=p[:,1]; dd=acceleration[name]

        rb,rc=coef['Calibrated ODE']
        if dd is None: dd=np.gradient(w,t,edge_order=2)
        residual=dd+G/L*np.sin(a)+rb*w+rc*np.abs(w)*w
        own=dd+G/L*np.sin(a)+b*w+c*np.abs(w)*w if coef[name] is not None else None
        energy=.5*w*w+G/L*(1-np.cos(a))
        predframe[name+'_angle']=a; predframe[name+'_omega']=w; predframe[name+'_residual_common']=residual; predframe[name+'_energy_per_L2']=energy
        rows.append({'method':name,'rmse_rad':float(np.sqrt(np.mean(e**2))),'mae_rad':float(np.mean(abs(e))),'max_abs_rad':float(np.max(abs(e))),'omega_rmse_rad_s':float(np.sqrt(np.mean((p[test,1]-wobs[test])**2))),'common_residual_rms_rad_s2':float(np.sqrt(np.mean(residual[test]**2))),'fit_s':costs[name][0],'evaluate_s':costs[name][1],'b_s_inv':float(b) if coef[name] is not None else None,'c_per_rad':float(c) if coef[name] is not None else None})
    for row in rows:
        row['optimizer_success']=bool(fitted.success) if row['method']=='Calibrated ODE' else (bool(effective.success) if row['method']=='ODE + effective length' else True)
        if row['method']=='ODE + effective length': row['effective_length_m']=float(effective.x[2])
    m=pd.DataFrame(rows).set_index('method'); base=float(m.loc['Calibrated ODE','rmse_rad']); pinn=float(m.loc['PINN','rmse_rad'])
    report={'dataset':meta,'settings':{'length_m':L,'start_s':float(sub.time.iloc[0]),'end_s':float(sub.time.iloc[-1]),'mode':mode,'fraction_requested':fraction,'epochs':epochs,'seed':seed,'physics_weight':weight,'lr':lr,'collocation':collocation},'counts':{'train':len(train),'test':len(test)},'improvement_vs_calibrated_pct':100*(base-pinn)/base if base>0 else None,'baseline_optimizer_success':bool(fitted.success),'protocol_version':'matched-split-soft-IC-strong-baselines','baseline_fitted_initial':list(fitted.x[2:]),'measured_initial':list(initial),'metrics':m.reset_index().to_dict('records'),'history':histories,'versions':{'python':platform.python_version(),'torch':torch.__version__,'numpy':np.__version__,'scipy':scipy.__version__,'platform':platform.platform()},'scope':'Within-record held-out angle reconstruction (sparse/gap) or tail extrapolation with physics collocation over known time domain. Not independent-record generalization. No measured targets generated.'}

    report['metrics']=json.loads(m.reset_index().to_json(orient='records'))
    return report,predframe

def live_results_root():
    return Path(os.environ.get('PINN_LAB_DATA',str(ROOT.parents[1]/'data')))/'empirical_runs'

def save(report,pred,root=None):
    import uuid
    folder=(root or live_results_root())/(time.strftime('%Y%m%d-%H%M%S')+'-'+uuid.uuid4().hex[:8]); folder.mkdir(parents=True)
    (folder/'report.json').write_text(json.dumps(report,indent=2,ensure_ascii=False,allow_nan=False)); pred.to_csv(folder/'predictions.csv',index=False)
    return folder

if __name__=='__main__':
    p=argparse.ArgumentParser(); p.add_argument('--length',type=int,default=3); p.add_argument('--condition',type=int,default=2); p.add_argument('--attempt',type=int,default=1); p.add_argument('--epochs',type=int,default=1000); p.add_argument('--seconds',type=float,default=6); p.add_argument('--mode',choices=['sparse','gap','tail'],default='gap'); p.add_argument('--fraction',type=float,default=.2); p.add_argument('--seed',type=int,default=17); p.add_argument('--all',action='store_true'); p.add_argument('--download-only',action='store_true'); a=p.parse_args()
    cases=[(l,c,r) for l in range(1,6) for c in range(1,4) for r in range(1,4)] if a.all else [(a.length,a.condition,a.attempt)]
    for l,c,r in cases:
        df,meta=get_record(l,c,r); print(meta['record'],meta['rows'],flush=True)
        if not a.download_only:
            report,pred=run(df,meta,LENGTHS[l-1],seconds=a.seconds,mode=a.mode,fraction=a.fraction,epochs=a.epochs,seed=a.seed); print(save(report,pred),report['improvement_vs_calibrated_pct'],flush=True)
