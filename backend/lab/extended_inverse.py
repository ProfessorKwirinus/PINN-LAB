"""Single-parameter identification on a shared time domain, with matched bank searches.
The bank is a computational design, not a set of measured observations.
"""
import time
import numpy as np
import torch
from scipy.optimize import minimize_scalar, least_squares
from itertools import product
from scipy.interpolate import PchipInterpolator
from .physics import SPECS, parameters, duration, reference
from .parametric import network, normalize, predict_states
from .research import INVERSE

MODELS = ('projectile','pendulum','drag','circuit','wave','orbit')
N_BANK=33
EXTRA_UNKNOWN={'pendulum':{'angle'},'drag':{'initial_speed'},'circuit':{'voltage','initial_fraction'},'wave':{'amplitude'},'projectile':set(),'orbit':set()}

def setup(model, supplied):
    if model not in MODELS: raise ValueError('unsupported_model')
    key, channel=INVERSE[model]
    p=parameters(model,supplied)
    lo,hi=SPECS[model].limits[key]
    end=min(duration(model,{**p,key:lo}),duration(model,{**p,key:hi}))
    return p,key,channel,lo,hi,end

def observations(p,model,key,channel,end,count,noise,seed):
    t=np.linspace(.04*end,.95*end,count)
    x=np.array([channel/64]) if model=='wave' else None
    exact=reference(model,p,np.r_[0.,t],x)[1:,0 if x is not None else channel]
    sigma=noise*max(float(np.ptp(exact)),.1*float(np.max(np.abs(exact))),1e-8)
    obs=exact+np.random.default_rng(seed).normal(0,sigma,count)
    return t,obs,exact,np.arange(count)%4!=3

def full(model,p,t,net=None):
    if net is None: return reference(model,p,t,np.linspace(0,1,65) if model=='wave' else None)
    out=predict_states(model,p,t,net)
    if model=='wave': out=p['amplitude']*out[:,0:1]*np.sin(np.pi*np.linspace(0,1,65)[None,:])
    return out

def bank_neural(model,ps,t,net):

    ns=[normalize(model,p) for p in ps]
    y=torch.tensor(np.stack([a[0] for a in ns]),dtype=torch.float32)
    features=torch.tensor(np.stack([a[1] for a in ns]),dtype=torch.float32)
    units=np.array([a[2] for a in ns]); scales=np.stack([a[3] for a in ns])
    result=[y.numpy().copy()*scales]
    with torch.inference_mode():
        for dt in np.diff(t):
            step=net.step
            if model=='orbit': step=min(step,max(.003,.014*float(y[:,:2].norm(dim=1).min())**1.5))
            if model=='drag': step=min(step,.025/max(1.,float(y[:,1].abs().max())))
            pieces=max(1,int(np.ceil(dt*units.max()/step)))
            h=torch.tensor((dt*units/pieces)[:,None],dtype=torch.float32)
            for _ in range(pieces): y=net(y,features,h)
            result.append(y.numpy().copy()*scales)
    out=np.stack(result,axis=1)
    if model=='wave': out=np.array([p['amplitude'] for p in ps])[:,None,None]*out[:,:,0:1]*np.sin(np.pi*np.linspace(0,1,65)[None,None,:])
    return out

def fit_bank(grid, trajectories, t_grid, t, obs, train):
    y=np.stack([np.interp(t,t_grid,v) for v in trajectories])
    losses=np.mean((y[:,train]-obs[train])**2,axis=1)

    a=y[:-1,train]; diff=y[1:,train]-a
    w=np.clip(np.sum((obs[train]-a)*diff,axis=1)/np.maximum(np.sum(diff**2,axis=1),1e-30),0,1)
    objective=np.mean((a+w[:,None]*diff-obs[train])**2,axis=1)
    i=int(np.argmin(objective)); estimate=float(grid[i]+w[i]*(grid[i+1]-grid[i]))
    return estimate,y[i]+w[i]*(y[i+1]-y[i]),losses,i

def metrics(pred,obs,train):
    return float(np.sqrt(np.mean((pred[train]-obs[train])**2))),float(np.sqrt(np.mean((pred[~train]-obs[~train])**2)))

def preview(model, supplied, noise=.01, seed=2026, count=16):
    p,key,ch,lo,hi,end=setup(model,supplied)
    t,obs,_,train=observations(p,model,key,ch,end,count,noise,seed)
    return {'model':model,'kind':'timeseries','t':t[train].tolist(),'observed':obs[train].tolist(),'holdout':[False]*int(train.sum()),'available':int(train.sum()),'held_out':int((~train).sum()),'known_params':{k:v for k,v in p.items() if k!=key},'parameter':key}

def run(model,supplied,noise=.01,seed=2026,count=16,custom=None):
    if custom is not None:
        a=np.asarray(custom,float)
        if a.ndim!=2 or a.shape[1]!=2 or not 8<=len(a)<=512 or not np.isfinite(a).all(): raise ValueError('invalid_observations')
        if a[0,0]<0 or np.any(np.diff(a[:,0])<=0): raise ValueError('invalid_time_order')
        supplied=dict(supplied)
        if 'duration' in SPECS[model].defaults and 'duration' not in supplied:
            supplied['duration']=max(float(a[-1,0]),SPECS[model].limits['duration'][0])
        key,_=INVERSE[model]
        missing=set(SPECS[model].defaults)-set(supplied)-{key}
        if missing:
            if not missing<=EXTRA_UNKNOWN[model]: raise ValueError('all_other_parameters_required')
            return run_multi_custom(model,supplied,a)
    p,key,ch,lo,hi,end=setup(model,supplied)
    if custom is not None:
        if key in supplied or set(supplied)!=(set(SPECS[model].defaults)-{key}): raise ValueError('all_other_parameters_required')
        a=np.asarray(custom,float)
        if a.ndim!=2 or a.shape[1]!=2 or not 8<=len(a)<=512 or not np.isfinite(a).all(): raise ValueError('invalid_observations')
        t,obs=a.T
        if t[0]<0 or np.any(np.diff(t)<=0): raise ValueError('invalid_time_order')
        if t[-1]>end: raise ValueError('invalid_duration')
        train=np.arange(len(t))%4!=3; exact=None
    else: t,obs,exact,train=observations(p,model,key,ch,end,count,noise,seed)
    dense=np.linspace(0,end,241); grid=np.linspace(lo,hi,N_BANK)
    ps=[{**p,key:float(v)} for v in grid]
    net,_=network(model)
    x=np.linspace(0,1,65) if model=='wave' else None
    methods=[]; rows=[]; banks={}; profiles={}
    for name,neural in [('PINN inverse',True),('Classical inverse',False)]:
        start=time.perf_counter()
        state_bank=bank_neural(model,ps,dense,net) if neural else np.stack([reference(model,q,dense,x) for q in ps])
        bank=state_bank[:,:,ch]; banks[name]=bank
        estimated,_,losses,i=fit_bank(grid,bank,dense,t,obs,train); profiles[name]=losses.tolist()
        def objective(value):
            state=full(model,{**p,key:float(value)},np.unique(np.r_[0.,t]),net if neural else None)
            tt=np.unique(np.r_[0.,t]); pred=state[np.searchsorted(tt,t),ch]
            return float(np.mean((pred[train]-obs[train])**2))
        a,b=grid[max(0,i-1)],grid[min(len(grid)-1,i+2)]
        opt=minimize_scalar(objective,bounds=(a,b),method='bounded',options={'xatol':1e-6*max(1.,hi-lo)})
        candidates=[float(opt.x),estimated,float(grid[i]),float(grid[i+1])]
        estimated=min(candidates,key=objective)
        q={**p,key:estimated}; state=full(model,q,dense,net if neural else None)
        tt=np.unique(np.r_[0.,t]); pred=full(model,q,tt,net if neural else None)[np.searchsorted(tt,t),ch]
        tr,ho=metrics(pred,obs,train)
        methods.append(dict(name=name,estimated_parameter=estimated,fitted_params=q,t_dense=dense.tolist(),dense=state[:,ch].tolist(),predicted=pred.tolist(),states=state.tolist()))
        rows.append(dict(method=name,estimated_parameter=estimated,train_rmse=tr,holdout_rmse=ho,full_rmse=None if exact is None else float(np.sqrt(np.mean((pred-exact)**2))),time_ms=(time.perf_counter()-start)*1000))
    start=time.perf_counter(); state=full(model,{**p,key:SPECS[model].defaults[key]},dense)
    nominal={**p,key:SPECS[model].defaults[key]}; tt=np.unique(np.r_[0.,t]); pred=full(model,nominal,tt)[np.searchsorted(tt,t),ch]
    tr,ho=metrics(pred,obs,train)
    methods.append(dict(name='Nominal physics',estimated_parameter=nominal[key],fitted_params=nominal,t_dense=dense.tolist(),dense=state[:,ch].tolist(),predicted=pred.tolist(),states=state.tolist()))
    rows.append(dict(method='Nominal physics',estimated_parameter=nominal[key],train_rmse=tr,holdout_rmse=ho,full_rmse=None if exact is None else float(np.sqrt(np.mean((pred-exact)**2))),time_ms=(time.perf_counter()-start)*1000))
    start=time.perf_counter(); interp=PchipInterpolator(t[train],obs[train]); pred=interp(t); tr,ho=metrics(pred,obs,train)
    methods.append(dict(name='PCHIP',estimated_parameter=None,t_dense=t.tolist(),dense=pred.tolist(),predicted=pred.tolist()))
    rows.append(dict(method='PCHIP',estimated_parameter=None,train_rmse=tr,holdout_rmse=ho,full_rmse=None if exact is None else float(np.sqrt(np.mean((pred-exact)**2))),time_ms=(time.perf_counter()-start)*1000))
    out=dict(kind='timeseries',model=model,parameter=key,parameter_true=None if custom is not None else p[key],known_params={k:v for k,v in p.items() if k!=key},settings=dict(noise=noise,seed=seed,observations=len(t)),origin='user observations' if custom is not None else 'synthetic independent reference',t=t.tolist(),observed=obs.tolist(),holdout=(~train).tolist(),methods=methods,summary=rows,profile=dict(x=grid.tolist(),pinn=profiles['PINN inverse'],classical_x=grid.tolist(),classical=profiles['Classical inverse']),bank_sweeps=True)
    if custom is None:
        out['dense_reference_t']=dense.tolist(); out['dense_reference']=full(model,p,dense)[:,ch].tolist()
        for variable,values,label in [('count',[8,12,16,24,32,48],'sensor_curve'),('noise',[0,.005,.01,.02,.05,.1],'noise_curve')]:
            result=[]
            for value in values:
                ts,os,_,tr=observations(p,model,key,ch,end,int(value) if variable=='count' else count,float(value) if variable=='noise' else noise,seed)
                for name,bank in banks.items():
                    estimate,pr,_,_=fit_bank(grid,bank,dense,ts,os,tr)
                    result.append({variable:value,'method':name,'holdout_rmse':metrics(pr,os,tr)[1],'parameter_error_percent':100*abs(estimate-p[key])/max(abs(p[key]),1e-12)})
            out[label]=result
    return out


def run_multi_custom(model, supplied, observations):
    """Joint bounded estimation on a training-only coarse grid and local refinement.
    Local Jacobian conditioning is a diagnostic, not a proof of global uniqueness.
    """
    key,ch=INVERSE[model]; spec=SPECS[model]
    if key in supplied or set(supplied)-set(spec.defaults): raise ValueError('invalid_known_parameters')
    known={k:float(v) for k,v in supplied.items()}; nominal=parameters(model,known)
    unknown=[key]+[k for k in spec.defaults if k not in known and k!=key]
    if not set(unknown[1:])<=EXTRA_UNKNOWN[model]: raise ValueError('all_other_parameters_required')
    t,obs=np.asarray(observations,float).T
    end=duration(model,nominal)
    if t[-1]>end: raise ValueError('invalid_duration')
    train=np.arange(t.size)%4!=3
    if train.sum()<2*len(unknown)+1: raise ValueError('insufficient_identification_data')
    lo=np.array([spec.limits[k][0] for k in unknown]); hi=np.array([spec.limits[k][1] for k in unknown])
    def unpack(z): return {**known,**dict(zip(unknown,map(float,lo+z*(hi-lo))))}
    tt=np.unique(np.r_[0.,t]); idx=np.searchsorted(tt,t); dense=np.linspace(0,end,241)
    net,_=network(model); sc=max(float(np.std(obs[train])),1e-6)
    grid=np.array(list(product(np.linspace(0,1,17),*[np.linspace(0,1,4) for _ in unknown[1:]])))
    candidates=[unpack(z) for z in grid]
    methods=[]; rows=[]
    def append_result(name,q,pred,state,elapsed,diag=None):
        tr,ho=metrics(pred,obs,train)
        estimated={k:q[k] for k in unknown} if diag is not None else {}
        methods.append(dict(name=name,estimated_parameter=q[key],estimated_params=estimated,fitted_params=q,t_dense=dense.tolist(),dense=state[:,ch].tolist(),predicted=pred.tolist(),states=state.tolist()))
        rows.append(dict(method=name,estimated_parameter=q[key],estimated_params=estimated,train_rmse=tr,holdout_rmse=ho,full_rmse=None,time_ms=elapsed,**(diag or {})))
    for name,neural in [('PINN inverse',True),('Classical inverse',False)]:
        started=time.perf_counter()
        coarse=bank_neural(model,candidates,tt,net) if neural else np.stack([full(model,q,tt) for q in candidates])
        losses=np.mean((coarse[:,idx[train],ch]-obs[train])**2,axis=1)
        starts=[]
        for i in np.argsort(losses):
            if not starts or all(np.linalg.norm(grid[i]-z)>.12 for z in starts): starts.append(grid[i])
            if len(starts)>=3: break
        def residual(z): return (full(model,unpack(z),tt,net if neural else None)[idx[train],ch]-obs[train])/sc
        fits=[least_squares(residual,z,bounds=(0.,1.),diff_step=.001,max_nfev=90,ftol=1e-7,xtol=1e-7,gtol=1e-7) for z in starts]
        opt=min(fits,key=lambda f:float(f.fun@f.fun)); q=unpack(opt.x)
        sv=np.linalg.svd(opt.jac,compute_uv=False)
        ratio=float(sv[-1]/max(sv[0],1e-15))
        diag={'converged':bool(opt.success),'jacobian_ratio':ratio,'weak_identifiability':bool(ratio<1e-4 or sv[-1]/np.sqrt(train.sum())<1e-4),'boundary':bool(np.any(opt.x<.001)|np.any(opt.x>.999))}
        pred=full(model,q,tt,net if neural else None)[idx,ch]; state=full(model,q,dense,net if neural else None)
        append_result(name,q,pred,state,(time.perf_counter()-started)*1000,diag)
    started=time.perf_counter(); pred=full(model,nominal,tt)[idx,ch]; state=full(model,nominal,dense)
    append_result('Nominal physics',nominal,pred,state,(time.perf_counter()-started)*1000)
    started=time.perf_counter(); interpolator=PchipInterpolator(t[train],obs[train]); pred=interpolator(t); tr,ho=metrics(pred,obs,train)
    methods.append(dict(name='PCHIP',estimated_parameter=None,t_dense=t.tolist(),dense=pred.tolist(),predicted=pred.tolist()))
    rows.append(dict(method='PCHIP',estimated_parameter=None,train_rmse=tr,holdout_rmse=ho,full_rmse=None,time_ms=(time.perf_counter()-started)*1000))
    return dict(kind='timeseries',model=model,parameter=key,parameter_true=None,known_params=known,unknown_params=unknown,settings=dict(observations=len(t)),origin='user observations',t=t.tolist(),observed=obs.tolist(),holdout=(~train).tolist(),methods=methods,summary=rows)
