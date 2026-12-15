"""Inverse identification with genuinely missing coefficients; never fabricate truth.
All optimizers see the same training observations. Bounds are those of the trained model.
"""
import time
import numpy as np
from scipy.optimize import least_squares
from scipy.interpolate import PchipInterpolator
from .physics import SPECS, parameters, duration
from .research import INVERSE, trace, channel_reference
from .parametric import network
from .insight import _plate_net
import torch

DEFAULTS={'oscillator':{'mass':1.,'stiffness':5.4,'amplitude':1.4,'duration':6.2,'damping':.62},'heat':{'ambient':18.,'amplitude':72.,'duration':2.4,'diffusivity':1.7}}

def rmse(a,b): return float(np.sqrt(np.mean((np.asarray(a)-np.asarray(b))**2)))

def fit_bounded(predict, known, unknown, limits, obs, train):
    lo=np.array([limits[k][0] for k in unknown]); hi=np.array([limits[k][1] for k in unknown])
    scale=max(float(np.std(obs[train])),1e-6)
    def unpack(x): return {**known, **dict(zip(unknown,lo+x*(hi-lo)))}
    def residual(x): return (predict(unpack(x))[train]-obs[train])/scale

    fits=[least_squares(residual,np.full(len(unknown),start),bounds=(0.,1.),diff_step=.001,max_nfev=120,ftol=1e-8,xtol=1e-8,gtol=1e-8) for start in (.25,.65)]
    best=min(fits,key=lambda f:float(np.dot(f.fun,f.fun)))
    sv=np.linalg.svd(best.jac,compute_uv=False)
    ratio=float(sv[-1]/max(sv[0],1e-15)) if len(sv) else 0.
    return unpack(best.x), {'converged':bool(best.success),'jacobian_ratio':ratio,'weak_identifiability':bool(ratio<1e-4 or sv[-1]/np.sqrt(train.sum())<1e-4),'boundary':bool(np.any(best.x<.001)|np.any(best.x>.999))}

def run_custom_series(model, observations, supplied):
    if model not in DEFAULTS: raise ValueError('unsupported_model')
    a=np.asarray(observations,float)
    if a.ndim!=2 or a.shape[1]!=2 or not 8<=len(a)<=512 or not np.isfinite(a).all(): raise ValueError('invalid_observations')
    t,obs=a.T
    if t[0]<0 or np.any(np.diff(t)<=0): raise ValueError('invalid_time_order')
    key,channel=INVERSE[model]; spec=SPECS[model]
    if set(supplied)-set(spec.defaults) or key in supplied: raise ValueError('invalid_known_parameters')
    p=parameters(model,supplied)
    if 'duration' not in supplied:

        p['duration']=max(float(t[-1]),spec.limits['duration'][0])
    if t[-1]>p['duration'] or p['duration']>spec.limits['duration'][1]: raise ValueError('invalid_duration')
    known={k:p[k] for k in supplied}; known['duration']=p['duration']
    unknown=[key]+[k for k in spec.defaults if k not in known and k!=key]
    if model=='oscillator' and 'mass' in unknown and 'stiffness' in unknown: raise ValueError('oscillator_scale_ambiguity')
    train=np.arange(len(t))%4!=3
    if train.sum()<2*len(unknown)+1: raise ValueError('insufficient_identification_data')
    net,_=network(model,None); dense_t=np.linspace(0,p['duration'],241)
    fns={'PINN inverse':lambda q,z:trace(model,q,z,net,channel),'Classical inverse':lambda q,z:channel_reference(model,q,z,channel)}
    methods=[]; rows=[]
    for name,fn in fns.items():
        start=time.perf_counter()
        fitted,diag=fit_bounded(lambda q:fn(q,t),known,unknown,spec.limits,obs,train)
        pred=fn(fitted,t); dense=fn(fitted,dense_t)
        elapsed=(time.perf_counter()-start)*1000
        methods.append({'name':name,'estimated_parameter':float(fitted[key]),'estimated_params':{k:float(fitted[k]) for k in unknown},'fitted_params':{k:float(v) for k,v in fitted.items()},'t_dense':dense_t.tolist(),'dense':dense.tolist(),'predicted':pred.tolist()})
        rows.append({'method':name,'estimated_parameter':float(fitted[key]),'estimated_params':methods[-1]['estimated_params'],'train_rmse':rmse(pred[train],obs[train]),'holdout_rmse':rmse(pred[~train],obs[~train]),'full_rmse':None,'time_ms':elapsed,**diag})
    start=time.perf_counter(); pred=channel_reference(model,p,t,channel); dense=channel_reference(model,p,dense_t,channel)
    methods.append({'name':'Nominal physics','estimated_parameter':p[key],'fitted_params':p,'t_dense':dense_t.tolist(),'dense':dense.tolist(),'predicted':pred.tolist()})
    rows.append({'method':'Nominal physics','estimated_parameter':p[key],'train_rmse':rmse(pred[train],obs[train]),'holdout_rmse':rmse(pred[~train],obs[~train]),'full_rmse':None,'time_ms':(time.perf_counter()-start)*1000})
    start=time.perf_counter(); interp=PchipInterpolator(t[train],obs[train]); pred=interp(t); dt=np.linspace(t[0],t[-1],241)
    methods.append({'name':'PCHIP','estimated_parameter':None,'t_dense':dt.tolist(),'dense':interp(dt).tolist(),'predicted':pred.tolist()})
    rows.append({'method':'PCHIP','estimated_parameter':None,'train_rmse':rmse(pred[train],obs[train]),'holdout_rmse':rmse(pred[~train],obs[~train]),'full_rmse':None,'time_ms':(time.perf_counter()-start)*1000})
    return {'kind':'timeseries','model':model,'parameter':key,'parameter_true':None,'origin':'user observations','known_params':known,'unknown_params':unknown,'nominal_params':p,'settings':{'observations':len(t)},'t':t.tolist(),'observed':obs.tolist(),'holdout':(~train).tolist(),'methods':methods,'summary':rows}

def plate_value(q, xyz, neural):
    t,x,y=xyz.T; alpha=q['alpha']
    if neural:
        net,_=_plate_net()
        with torch.inference_mode():
            u=net(torch.tensor(np.c_[x,y,t,np.full(len(t),alpha)],dtype=torch.float32)).numpy().reshape(-1)
    else: u=np.sin(np.pi*x)*np.sin(np.pi*y)*np.exp(-2*np.pi**2*alpha*t)+.35*np.sin(2*np.pi*x)*np.sin(np.pi*y)*np.exp(-5*np.pi**2*alpha*t)
    return q['ambient']+q['amplitude']*u

def run_custom_plate(observations,supplied,resolution=25):
    a=np.asarray(observations,float)
    if a.ndim!=2 or a.shape[1]!=4 or not 12<=len(a)<=2048 or not np.isfinite(a).all() or np.any(a[:,:3]<0) or np.any(a[:,:3]>1) or len(np.unique(a[:,:3],axis=0))!=len(a): raise ValueError('invalid_plate_observations')
    if set(supplied)-{'ambient','amplitude'}: raise ValueError('invalid_known_parameters')
    limits={'alpha':(.03,.15),'amplitude':(20.,120.),'ambient':(10.,35.)}
    for k,v in supplied.items():
        if not limits[k][0]<=v<=limits[k][1]: raise ValueError('invalid_known_parameters')

    a=a[np.lexsort((a[:,2],a[:,1],a[:,0]))]; xyz=a[:,:3]; obs=a[:,3]; train=np.arange(len(a))%4!=3
    unknown=[k for k in limits if k not in supplied]
    if len(np.unique(xyz[train,0]))<2 or train.sum()<2*len(unknown)+1: raise ValueError('insufficient_identification_data')
    side=np.linspace(0,1,resolution); xx,yy=np.meshgrid(side,side); frame=float(np.median(xyz[:,0])); grid=np.c_[np.full(xx.size,frame),xx.ravel(),yy.ravel()]
    methods=[]; rows=[]; fields={}
    for name,neural in [('PINN inverse',True),('Classical inverse',False),('Nominal physics',False)]:
        start=time.perf_counter()
        if name=='Nominal physics': q={**{'alpha':.09,'amplitude':80.,'ambient':20.},**supplied}; diag={}
        else: q,diag=fit_bounded(lambda p:plate_value(p,xyz,neural),supplied,unknown,limits,obs,train)
        pred=plate_value(q,xyz,neural); field=plate_value(q,grid,neural).reshape(xx.shape).tolist()
        fields[name]=field; elapsed=(time.perf_counter()-start)*1000
        methods.append({'method':name,'alpha_estimated':float(q['alpha']),'estimated_params':({k:float(q[k]) for k in unknown} if name!='Nominal physics' else {}),'holdout_rmse':rmse(pred[~train],obs[~train]),'train_rmse':rmse(pred[train],obs[train]),'time_ms':elapsed,'predicted':pred.tolist(),**diag})
    return {'kind':'plate_custom','model':'plate','origin':'user observations','parameter_true':None,'known_params':supplied,'unknown_params':unknown,'sensor_xy':np.unique(xyz[:,1:],axis=0).tolist(),'t':xyz[:,0].tolist(),'xy':xyz[:,1:].tolist(),'observed':obs.tolist(),'holdout':(~train).tolist(),'methods':methods,'pinn_mid':fields['PINN inverse'],'classical_mid':fields['Classical inverse'],'idw_mid':fields['Nominal physics'],'field_time':frame,'side':side.tolist()}
