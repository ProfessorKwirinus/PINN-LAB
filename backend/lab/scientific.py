import time
from pathlib import Path
import numpy as np
import torch
from scipy.optimize import least_squares
from .physics import SPECS, parameters, duration
from .research import INVERSE, trace, channel_reference
from .parametric import network
from .plate import PATH, PlatePINN
from functools import lru_cache

PLATE_DEFAULTS = {'alpha': .09, 'amplitude': 80., 'ambient': 20.}
PLATE_LIMITS = {'alpha': [.03,.15], 'amplitude':[20.,120.], 'ambient':[10.,35.]}


def schema(model):
    if model == 'plate':
        return {'defaults': PLATE_DEFAULTS, 'limits': PLATE_LIMITS, 'channels': ['T (°C)'], 'equation': 'T_t = α(T_xx + T_yy)', 'default_channel': 0}
    if model not in SPECS:
        raise ValueError('Unknown model')
    s = SPECS[model]
    labels = s.labels if model not in ('heat','wave') else [f'{s.labels[0]} · x/L={i/64:.3f}' for i in range(65)]
    return {'defaults':s.defaults,'limits':s.limits,'channels':labels,'equation':s.equation,'default_channel':INVERSE[model][1]}


def training_metadata(model, path=None):
    raw = torch.load(PATH if model == 'plate' else path, map_location='cpu', weights_only=True)['metadata'] if model == 'plate' or path is not None else network(model)[1]
    result = dict(raw)
    count = int(result.get('steps', 0))
    stride = 25 if model == 'plate' else 20
    steps = list(range(1, count + 1, stride))
    if count and (not steps or steps[-1] != count):
        steps.append(count)
    loss = result.get('loss', [])
    if len(steps) == len(loss):
        result['loss_steps'] = steps
    else:
        result['loss_steps'] = []
    result['architecture'] = 'PlatePINN · PDE' if model == 'plate' else 'Flow · physics-informed correction'
    return result


def finite(v):
    return np.asarray(v, dtype=float)


@lru_cache(maxsize=4)
def plate_network(mtime):
    n=PlatePINN()
    n.load_state_dict(torch.load(PATH,map_location='cpu',weights_only=True)['state_dict'])
    return n.eval()


def forward(model, p, coords, neural=True, path=None):
    a=finite(coords)
    if model=='plate':
        t,x,y=a.T
        if neural:
            net=plate_network(PATH.stat().st_mtime_ns)
            with torch.inference_mode():
                u=net(torch.tensor(np.c_[x,y,t,np.full(len(t),p['alpha'])],dtype=torch.float32)).numpy().ravel()
        else:
            u=np.sin(np.pi*x)*np.sin(np.pi*y)*np.exp(-2*np.pi**2*p['alpha']*t)+.35*np.sin(2*np.pi*x)*np.sin(np.pi*y)*np.exp(-5*np.pi**2*p['alpha']*t)
        return p['ambient']+p['amplitude']*u
    net=network(model,path)[0] if neural else None
    output=np.empty(len(a))
    for ch in np.unique(a[:,1]).astype(int):
        mask=a[:,1]==ch
        t=a[mask,0]
        if np.all(t==0) and not neural:
            output[mask]=channel_reference(model,p,np.r_[0.,1e-8],ch)[0]
        else:
            output[mask]=trace(model,p,t,net,ch) if neural else channel_reference(model,p,t,ch)
    if not np.isfinite(output).all():
        raise ValueError('Nonfinite model prediction')
    return output


def measurement_interval(values, uncertainty):
    mode=uncertainty.get('mode','none')
    value=float(uncertainty.get('value',0))
    k=float(uncertainty.get('k',2))
    if not np.isfinite([value,k]).all() or value<0 or k<=0 or mode not in ('none','absolute','relative','resolution','standard'):
        raise ValueError('Invalid uncertainty settings')
    y=finite(values)
    if mode=='none': return None
    if value<=0: raise ValueError('Uncertainty must be positive; use none if unknown')
    if mode=='absolute': return np.full_like(y,value)
    if mode=='relative': return abs(y)*value/100
    if mode=='resolution': return np.full_like(y,value/2)
    return np.full_like(y,value*k)


def diagnostics(y,pred,holdout,interval):
    y,pred=finite(y),finite(pred)
    mask=np.asarray(holdout,bool)
    e=pred-y
    out={'residual':e.tolist(),'absolute_error':abs(e).tolist()}
    for key,sel in [('fit',~mask),('holdout',mask),('all',np.ones(len(y),bool))]:
        r=e[sel]
        v={'n':int(sel.sum()),'rmse':None,'mae':None,'bias':None,'max_abs':None,'coverage':None,'outside':None}
        if len(r):
            v.update(rmse=float(np.sqrt(np.mean(r*r))),mae=float(np.mean(abs(r))),bias=float(np.mean(r)),max_abs=float(max(abs(r))))
            if interval is not None:
                inside=abs(r)<=interval[sel]
                v.update(coverage=float(inside.mean()),outside=int((~inside).sum()))
        out[key]=v
    out['inside']=None if interval is None else (abs(e)<=interval).tolist()
    out['lag1_residual_correlation']=float(np.corrcoef(e[:-1],e[1:])[0,1]) if len(e)>3 and np.std(e[:-1])>0 and np.std(e[1:])>0 else None
    out['normalized_residual']=None if interval is None else [float(x/h) if h>0 else None for x,h in zip(e,interval)]
    return out


def ambiguities(model, unknown, coords):
    u=set(unknown); notes=[]
    groups={'oscillator':[({'mass','stiffness','damping'},'Only k/m and c/m are identifiable from displacement in this model.')], 'pendulum':[({'gravity','length'},'Only g/L is identifiable from angle.')], 'drag':[({'mass','drag'},'Only b/m is identifiable from the trajectory.')], 'circuit':[({'resistance','capacitance'},'Only R·C is identifiable from voltage.')], 'projectile':[({'speed','angle'},'A single coordinate may identify only one velocity component; use x and y observations.') ]}
    for keys,note in groups.get(model,[]):
        if keys<=u and (model!='projectile' or len(set(coords[:,1]))==1): notes.append(note)
    return notes


def run(model, supplied, observations, uncertainty, inverse=True, seed=2026, holdout_fraction=.25, starts=4, max_nfev=80, channel=None, path=None, split_override=None):
    start=time.perf_counter()
    spec=schema(model); defaults=spec['defaults']; limits=spec['limits']; known={k:float(v) for k,v in supplied.items()}
    if set(known)-set(defaults): raise ValueError('Unknown parameter names')
    for k,v in known.items():
        if not np.isfinite(v) or not limits[k][0]<=v<=limits[k][1]: raise ValueError(f'{k} outside trained domain {limits[k]}')
    channel=spec['default_channel'] if channel is None else int(channel)
    if not 0<=channel<len(spec['channels']): raise ValueError('Invalid channel')
    if not observations and inverse: raise ValueError('Enter measured points before inverse identification')
    a=finite(observations) if observations else np.empty((0,4 if model=='plate' else 3))
    split=None
    if split_override is not None:
        if len(split_override)!=len(a): raise ValueError("Partition length must match observations")
        split=np.asarray(split_override,dtype=bool)
    if len(a):
        if a.ndim!=2 or not np.isfinite(a).all() or len(a)>2048: raise ValueError('Invalid observation rows')
        if model=='plate':
            if a.shape[1]!=4 or np.any(a[:,:3]<0) or np.any(a[:,:3]>1): raise ValueError('Plate rows: t,x,y,T; coordinates in [0,1]')
        else:
            if a.shape[1]==2: a=np.c_[a[:,0],np.full(len(a),channel),a[:,1]]
            if a.shape[1]!=3 or np.any(a[:,0]<0) or np.any(a[:,1]!=a[:,1].astype(int)) or np.any(a[:,1]<0) or np.any(a[:,1]>=len(spec['channels'])): raise ValueError('Rows: t,value or t,channel,value')
        order=np.lexsort(tuple(a[:,i] for i in reversed(range(a.shape[1]-1))))
        a=a[order]
        if split is not None: split=split[order]
        if len(np.unique(a[:,:-1],axis=0))!=len(a): raise ValueError('Duplicate measurement coordinates; aggregate replicates separately')
    if 'duration' in defaults and 'duration' not in known:
        known['duration']=max(limits['duration'][0],float(a[:,0].max())) if len(a) else defaults['duration']
        if known['duration']>limits['duration'][1]: raise ValueError('Observation horizon outside trained domain')
    if len(a) and 'duration' in known and a[:,0].max()>known['duration']+1e-10: raise ValueError('Observations exceed selected duration')
    if model=='projectile' and len(a) and a[:,0].max()>6.: raise ValueError('Projectile time exceeds supported 6 s free-flight window')
    unknown=[k for k in defaults if k not in known]
    if not inverse and unknown: raise ValueError('Forward calculation requires every physical parameter')
    if inverse and not unknown: raise ValueError('Mark at least one parameter as unknown')
    hold=np.zeros(len(a),bool) if split is None else split.copy()
    if inverse:
        unique=np.unique(a[:,0]); n_test=max(1,int(round(len(unique)*holdout_fraction))) if holdout_fraction>0 else 0
        if n_test and split is None: hold=np.isin(a[:,0],unique[np.linspace(1,len(unique)-1,n_test,dtype=int)])
        if len(unique)<4 or (~hold).sum()<max(4,2*len(unknown)+1): raise ValueError('Insufficient training observations for number of unknown parameters')
    coords=a[:,:-1]; y=a[:,-1]; interval=measurement_interval(y,uncertainty)
    q=dict(known); diag={}; estimated={}; combinations={}
    if inverse:
        lo=finite([limits[k][0] for k in unknown]); hi=finite([limits[k][1] for k in unknown]); span=hi-lo
        mask=~hold
        scale=np.ones(len(y))
        for ch in (np.unique(coords[:,1]) if model!='plate' else [0]):
            sel=coords[:,1]==ch if model!='plate' else np.ones(len(y),bool)
            v=y[sel&mask]; scale[sel]=max(float(np.std(v)) if len(v) else 0.,float(np.max(abs(v)))*.01 if len(v) else 0.,1e-6)
        if uncertainty.get('mode')=='standard' and interval is not None: scale=np.maximum(interval/float(uncertainty.get('k',2)),1e-10)
        def unpack(z): return {**known,**dict(zip(unknown,map(float,lo+span*z)))}
        def residual(z): return (forward(model,unpack(z),coords[mask],True,path)-y[mask])/scale[mask]
        def jac(z):
            columns=[]
            for i in range(len(z)):
                zl=z.copy(); zh=z.copy(); zl[i]=max(0.,z[i]-.002); zh[i]=min(1.,z[i]+.002)
                columns.append((residual(zh)-residual(zl))/(zh[i]-zl[i]))
            return np.stack(columns,axis=1)
        rng=np.random.default_rng(seed)
        nominal=np.clip(finite([defaults[k] for k in unknown])-lo,0,span)/span
        guesses=[nominal,np.full(len(unknown),.5)]+[rng.uniform(.1,.9,len(unknown)) for _ in range(max(0,starts-2))]
        fits=[least_squares(residual,z,jac=jac,bounds=(0.,1.),max_nfev=max_nfev,ftol=1e-7,xtol=1e-6,gtol=1e-6) for z in guesses[:starts]]
        opt=min(fits,key=lambda f:float(f.fun@f.fun)); q=unpack(opt.x)
        sv=np.linalg.svd(opt.jac,compute_uv=False); rank=int(np.sum(sv>max(sv[0]*.003,1e-5)))
        structural=ambiguities(model,unknown,coords)
        boundary=bool(np.any(opt.x<.002)|np.any(opt.x>.998))
        weak=rank<len(unknown) or bool(structural)
        estimates=[unpack(f.x) for f in fits]
        costs=[float(f.fun@f.fun) for f in fits]
        similar=[p for p,c in zip(estimates,costs) if c<=min(costs)*1.05+1e-6]
        spread={k:float(max(p[k] for p in similar)-min(p[k] for p in similar)) for k in unknown}
        multiple=any(spread[k]>.05*(limits[k][1]-limits[k][0]) for k in unknown)
        weak=weak or multiple
        diag={'rank':rank,'unknown_count':len(unknown),'singular_values':sv.tolist(),'weak_identifiability':weak,'structural_ambiguities':structural,'boundary':boundary,'converged':bool(opt.success),'starts':len(fits),'objective_values':costs,'near_optimal_spread':spread,'parameter_standard_errors':None,'status':'non_unique_or_weak' if weak else ('boundary_or_not_converged' if boundary or not opt.success else 'locally_identifiable')}
        if not weak and not boundary and opt.success and uncertainty.get('mode')=='standard':
            cov=np.linalg.inv(opt.jac.T@opt.jac)
            diag['parameter_standard_errors']={k:float(v) for k,v in zip(unknown,np.sqrt(np.maximum(np.diag(cov),0))*span)}
        estimated={k:q[k] for k in unknown}
        if model=='oscillator': combinations={'k/m':q['stiffness']/q['mass'],'c/m':q['damping']/q['mass']}
        if model=='pendulum': combinations={'g/L':q['gravity']/q['length']}
        if model=='drag': combinations={'b/m':q['drag']/q['mass']}
        if model=='circuit': combinations={'R·C':q['resistance']*q['capacitance']}
    if model=='projectile' and len(a) and a[:,0].max()>duration(model,q):
        diag['free_flight_warning']=True
    fit_ms=(time.perf_counter()-start)*1000
    end=1. if model=='plate' else duration(model,q)
    if len(a): end=max(end,float(a[:,0].max()))
    t=np.linspace(0,end,241)
    dense_coords=np.c_[t,np.full(len(t),.5),np.full(len(t),.5)] if model=='plate' else np.c_[t,np.full(len(t),channel)]
    pred_dense=forward(model,q,dense_coords,True,path); direct_dense=forward(model,q,dense_coords,False,path)
    p=forward(model,q,coords,True,path) if len(a) else np.empty(0)
    d=forward(model,q,coords,False,path) if len(a) else np.empty(0)
    v={'measurement_interval':None if interval is None else interval.tolist(),'pinn':diagnostics(y,p,hold,interval),'forward_physics':diagnostics(y,d,hold,interval),'forward_minus_pinn':(d-p).tolist()}
    by_channel={}
    dense_by_channel={str(channel):{'pinn':pred_dense.tolist(),'forward':direct_dense.tolist()}}
    if model!='plate' and len(a):
        for ch in np.unique(coords[:,1]).astype(int):
            sel=coords[:,1]==ch
            by_channel[str(ch)]={'label':spec['channels'][ch],'pinn':diagnostics(y[sel],p[sel],hold[sel],None if interval is None else interval[sel]),'forward_physics':diagnostics(y[sel],d[sel],hold[sel],None if interval is None else interval[sel])}
            if ch!=channel:
                dc=np.c_[t,np.full(len(t),ch)]
                dense_by_channel[str(ch)]={'pinn':forward(model,q,dc,True,path).tolist(),'forward':forward(model,q,dc,False,path).tolist()}
        if len(by_channel)>1:
            for method in ('pinn','forward_physics'):
                v[method]['lag1_residual_correlation']=None
                for group in ('fit','holdout','all'):
                    for metric in ('rmse','mae','bias','max_abs'): v[method][group][metric]=None
    training=training_metadata(model,path)
    return {'model':model,'training':training,'by_channel':by_channel,'dense_by_channel':dense_by_channel,'mode':'inverse' if inverse else 'forward','params':q,'known_params':known,'estimated_params':estimated,'identifiable_combinations':combinations,'identification':diag,'coords':coords.tolist(),'observed':y.tolist(),'holdout':hold.tolist(),'pinn':p.tolist(),'forward_physics':d.tolist(),'t_dense':t.tolist(),'pinn_dense':pred_dense.tolist(),'forward_dense':direct_dense.tolist(),'channel':channel,'channel_label':spec['channels'][channel],'verification':v,'uncertainty':uncertainty,'fit_ms':fit_ms,'seed':seed,'measurement_source':'user supplied' if len(a) else 'none','assumptions':'Fixed model family, trained bounds and prescribed initial/boundary condition forms; not arbitrary object discovery.'}


def legacy_verification(result, uncertainty=None):
    kind=result.get('kind')
    if result.get('origin')=='codee laboratory' or kind not in ('timeseries','plate_sparse','plate_custom'):
        return result
    if kind=='timeseries':
        model=result['model']; method=result['methods'][0]
        q=method.get('fitted_params') or {**result['known_params'],result['parameter']:method['estimated_parameter']}
        q=parameters(model,q); ch=INVERSE[model][1]
        coords=np.c_[result['t'],np.full(len(result['t']),ch)]; y=finite(result['observed']); hold=result['holdout']
    elif kind=='plate_custom':
        model='plate'; method=result['methods'][0]; q={**result['known_params'],**method['estimated_params']}
        coords=np.c_[result['t'],result['xy']]; y=finite(result['observed']); hold=result['holdout']
    else:
        model='plate'; method=result['methods'][0]; q={**result['true'],'alpha':method['alpha_estimated']}
        train=result['train_times']; test=result['hold_times']; all_indices=list(train)
        coords=np.array([[result['times'][int(i)],*xy] for i in all_indices for xy in result['sensor_xy']]); y=finite(result['observed']).ravel()
        if len(y)!=len(coords):
            return result
        hold=[i in test for i in all_indices for _ in result['sensor_xy']]
    if uncertainty is None:
        sigma=result.get('sigma')
        if sigma is None and kind=='timeseries' and result.get('parameter_true') is not None:
            truth={**q,result['parameter']:result['parameter_true']}
            exact=forward(model,truth,coords,False)
            sigma=float(result.get('settings',{}).get('noise',0))*max(float(np.ptp(exact)),.1*float(np.max(abs(exact))),1e-8)
        uncertainty={'mode':'standard','value':float(sigma),'k':2} if sigma is not None and sigma>0 else {'mode':'none'}
    h=measurement_interval(y,uncertainty)
    p=forward(model,q,coords,True); d=forward(model,q,coords,False)
    result['forward_verification']={'model':model,'params':q,'coords':coords.tolist(),'observed':y.tolist(),'holdout':list(hold),'pinn':p.tolist(),'forward_physics':d.tolist(),'measurement_interval':None if h is None else h.tolist(),'pinn_metrics':diagnostics(y,p,hold,h),'forward_metrics':diagnostics(y,d,hold,h),'uncertainty':uncertainty}
    return result


def example(model, supplied, channel, count, noise, seed):
    spec=schema(model); p={**spec['defaults'],**supplied}
    for k,v in p.items():
        if k not in spec['limits'] or not spec['limits'][k][0]<=v<=spec['limits'][k][1]: raise ValueError('Invalid example parameters')
    if model=='plate':
        times=np.linspace(0,1,count); coords=np.array([[t,x,y] for t in times for x,y in [(.25,.25),(.5,.5),(.75,.75)]])
    else:
        if channel is None: channel=spec['default_channel']
        if not 0<=channel<len(spec['channels']): raise ValueError('Invalid channel')
        times=np.linspace(0,duration(model,p),count); coords=np.c_[times,np.full(len(times),channel)]
    y=forward(model,p,coords,False); sigma=noise*max(float(np.ptp(y)),float(np.max(abs(y)))*.1,1e-9)
    z=y+np.random.default_rng(seed).normal(0,sigma,len(y))
    return {'observations':np.c_[coords,z].tolist(),'sigma':sigma,'origin':'synthetic control','reference_parameters':p}
