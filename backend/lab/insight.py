import time
from functools import lru_cache
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.optimize import minimize_scalar
from .physics import SPECS, parameters, duration, reference
from .research import INVERSE, inverse, trace, channel_reference
from .parametric import network
from .plate import PlatePINN
import torch


def _median(xs):
    xs=sorted(float(x) for x in xs)
    if not xs:
        return None
    n=len(xs)
    return xs[n//2] if n%2 else .5*(xs[n//2-1]+xs[n//2])


def _obs_from_truth(model,p,channel,count,noise,seed):
    rng=np.random.default_rng(seed)
    lo,hi=SPECS[model].limits[INVERSE[model][0]]
    end=min(duration(model,{**p,INVERSE[model][0]:lo}),duration(model,{**p,INVERSE[model][0]:hi}),duration(model,p))
    t=np.linspace(end*.04,end*.95,count)
    exact=channel_reference(model,p,t,channel)
    sigma=noise*max(float(np.ptp(exact)), float(np.max(np.abs(exact)))*.1, 1e-8)
    obs=exact+rng.normal(0.,sigma,t.size)
    holdout=np.arange(t.size)%4==3
    return t,obs,exact,holdout,sigma


def _estimate_classical(model,p,key,channel,t,obs,train):
    lo,hi=SPECS[model].limits[key]
    def objective(value):
        q={**p,key:float(value)}
        pred=channel_reference(model,q,t,channel)
        return float(np.mean((pred[train]-obs[train])**2))
    grid=np.linspace(lo,hi,60)
    vals=np.array([objective(v) for v in grid])
    k=int(np.argmin(vals))
    a,b=grid[max(0,k-1)],grid[min(len(grid)-1,k+1)]
    best=float(grid[k])
    if b>a:
        opt=minimize_scalar(objective,bounds=(a,b),method='bounded',options={'xatol':1e-8*max(1.,hi-lo)})
        if opt.fun<vals[k]:
            best=float(opt.x)
    pred=channel_reference(model,{**p,key:best},t,channel)
    dense_t=np.linspace(0,duration(model,p),241)
    dense=channel_reference(model,{**p,key:best},dense_t,channel)
    return {'estimated':best,'predicted':pred,'t_dense':dense_t,'dense':dense,'profile_x':grid,'profile_y':vals}


def _estimate_nominal(model,p,key,channel,t):
    nominal=SPECS[model].defaults[key]
    pred=channel_reference(model,{**p,key:nominal},t,channel)
    dense_t=np.linspace(0,duration(model,p),241)
    dense=channel_reference(model,{**p,key:nominal},dense_t,channel)
    return {'estimated':nominal,'predicted':pred,'t_dense':dense_t,'dense':dense}


def _estimate_pchip(t,obs,train):
    interp=PchipInterpolator(t[train],obs[train],extrapolate=True)
    pred=np.asarray(interp(t),float)
    dense_t=np.linspace(t[0],t[-1],241)
    dense=np.asarray(interp(dense_t),float)
    return {'predicted':pred,'t_dense':dense_t,'dense':dense}


def _rmse(a,b):
    a=np.asarray(a,float); b=np.asarray(b,float)
    return float(np.sqrt(np.mean((a-b)**2)))


def _run_inverse_case(model, supplied=None, noise=.01, seed=2026, observations=24):
    curated={'oscillator':{'damping':0.62,'stiffness':5.4,'amplitude':1.4,'duration':6.2},'heat':{'diffusivity':1.7,'amplitude':72.,'ambient':18.,'duration':2.4},'drag':{'drag':0.09,'mass':1.6,'initial_speed':3.5,'duration':4.4},'pendulum':{'length':1.55,'angle':58.,'duration':6.4}}
    supplied=parameters(model, {**curated.get(model,{}), **(supplied or {})})
    key,channel=INVERSE[model]
    t,obs,exact,holdout,sigma=_obs_from_truth(model,supplied,channel,observations,noise,seed)
    obs_pairs=np.c_[t,obs].tolist()

    tic=time.perf_counter(); pin= inverse(model,supplied,noise=noise,seed=seed,observations=obs_pairs)
    net,_=network(model,None)
    train=~holdout
    dense_t=np.linspace(0,duration(model,supplied),241)
    pred_dense=trace(model,{**supplied,key:pin['estimated']},dense_t,net,channel)
    pred_obs=np.array(pin['predicted'],float)
    pinn_ms=1000*(time.perf_counter()-tic)

    tic=time.perf_counter(); cls=_estimate_classical(model,supplied,key,channel,t,obs,train); classical_ms=1000*(time.perf_counter()-tic)
    tic=time.perf_counter(); nominal=_estimate_nominal(model,supplied,key,channel,t); nominal_ms=1000*(time.perf_counter()-tic)
    tic=time.perf_counter(); pchip=_estimate_pchip(t,obs,train); pchip_ms=1000*(time.perf_counter()-tic)

    methods={
        'PINN inverse': {'estimated':pin['estimated'],'predicted':pred_obs,'dense_t':dense_t,'dense':pred_dense,'ms':pinn_ms},
        'Classical inverse': {'estimated':cls['estimated'],'predicted':cls['predicted'],'dense_t':cls['t_dense'],'dense':cls['dense'],'ms':classical_ms},
        'Nominal physics': {'estimated':nominal['estimated'],'predicted':nominal['predicted'],'dense_t':nominal['t_dense'],'dense':nominal['dense'],'ms':nominal_ms},
        'PCHIP': {'estimated':None,'predicted':pchip['predicted'],'dense_t':pchip['t_dense'],'dense':pchip['dense'],'ms':pchip_ms},
    }
    rows=[]
    for name,m in methods.items():
        rows.append({
            'method':name,
            'train_rmse':_rmse(m['predicted'][train],obs[train]),
            'holdout_rmse':_rmse(m['predicted'][holdout],obs[holdout]),
            'full_rmse':_rmse(m['predicted'],exact),
            'time_ms':float(m['ms']),
            'estimated_parameter': None if m['estimated'] is None else float(m['estimated']),
        })

    sensor_curve=[]
    for count in [8,12,16,24,32]:
        tt,oo,ee,hh,_=_obs_from_truth(model,supplied,channel,count,noise,seed)
        tr=~hh
        pin2=inverse(model,supplied,noise=noise,seed=seed,observations=np.c_[tt,oo].tolist())
        net2,_=network(model,None)
        ppin=np.array(pin2['predicted'])
        cls2=_estimate_classical(model,supplied,key,channel,tt,oo,tr)
        pchip2=_estimate_pchip(tt,oo,tr)
        sensor_curve.extend([
            {'count':count,'method':'PINN inverse','holdout_rmse':_rmse(ppin[hh],oo[hh]),'parameter_error_percent':100*abs(pin2['estimated']-supplied[key])/max(abs(supplied[key]),1e-9)},
            {'count':count,'method':'Classical inverse','holdout_rmse':_rmse(cls2['predicted'][hh],oo[hh]),'parameter_error_percent':100*abs(cls2['estimated']-supplied[key])/max(abs(supplied[key]),1e-9)},
            {'count':count,'method':'PCHIP','holdout_rmse':_rmse(pchip2['predicted'][hh],oo[hh]),'parameter_error_percent':None},
        ])
    noise_curve=[]
    for noi in [0,.005,.01,.02,.05]:
        tt,oo,ee,hh,_=_obs_from_truth(model,supplied,channel,observations,noi,seed)
        tr=~hh
        pin2=inverse(model,supplied,noise=noi,seed=seed,observations=np.c_[tt,oo].tolist())
        cls2=_estimate_classical(model,supplied,key,channel,tt,oo,tr)
        pchip2=_estimate_pchip(tt,oo,tr)
        noise_curve.extend([
            {'noise':noi,'method':'PINN inverse','holdout_rmse':_rmse(np.array(pin2['predicted'])[hh],oo[hh]),'parameter_error_percent':100*abs(pin2['estimated']-supplied[key])/max(abs(supplied[key]),1e-9)},
            {'noise':noi,'method':'Classical inverse','holdout_rmse':_rmse(cls2['predicted'][hh],oo[hh]),'parameter_error_percent':100*abs(cls2['estimated']-supplied[key])/max(abs(supplied[key]),1e-9)},
            {'noise':noi,'method':'PCHIP','holdout_rmse':_rmse(pchip2['predicted'][hh],oo[hh]),'parameter_error_percent':None},
        ])
    return {
        'kind':'timeseries','model':model,'title':SPECS[model].title,'parameter':key,'parameter_true':supplied[key],'channel':channel,
        'known_params':{k:v for k,v in supplied.items() if k!=key},'settings':{'noise':noise,'seed':seed,'observations':observations},
        'notes':'Synthetic inverse benchmark: observations are generated from the reference equation with noise; training and holdout are split in time. Use this to study when a physics-guided surrogate is useful, not as laboratory evidence.',
        't':t.tolist(),'observed':obs.tolist(),'exact':exact.tolist(),'holdout':holdout.tolist(),'sigma':float(sigma),
        'dense_reference_t':dense_t.tolist(),'dense_reference':channel_reference(model,supplied,dense_t,channel).tolist(),
        'methods':[{'name':k,'estimated_parameter':v['estimated'],'t_dense':v['dense_t'].tolist(),'dense':v['dense'].tolist(),'predicted':np.asarray(v['predicted']).tolist()} for k,v in methods.items()],
        'summary':rows,'sensor_curve':sensor_curve,'noise_curve':noise_curve,
        'profile':{'x':[p[0] for p in pin['profile']], 'pinn':[p[1] for p in pin['profile']], 'classical_x':cls['profile_x'].tolist(), 'classical':[float(x) for x in cls['profile_y']]},
    }


@lru_cache(maxsize=1)
def _plate_net():
    from .plate import PATH
    saved=torch.load(PATH,map_location='cpu',weights_only=True)
    net=PlatePINN(); net.load_state_dict(saved['state_dict']); net.eval()
    return net, saved['metadata']


def _plate_exact(alpha, side, times):
    tt,yy,xx=np.meshgrid(times,side,side,indexing='ij')
    exact=np.sin(np.pi*xx)*np.sin(np.pi*yy)*np.exp(-2*np.pi**2*alpha*tt)+.35*np.sin(2*np.pi*xx)*np.sin(np.pi*yy)*np.exp(-5*np.pi**2*alpha*tt)
    return exact


def _plate_pinn(alpha, side, times):
    net,_=_plate_net()
    tt,yy,xx=np.meshgrid(times,side,side,indexing='ij')
    q=np.stack([xx,yy,tt,np.full_like(xx,alpha)],axis=-1)
    with torch.inference_mode():
        pred=net(torch.from_numpy(q.reshape(-1,4)).float()).numpy().reshape(q.shape[:-1])
    return pred


def _sensor_layout(count):
    presets={4:[(0.2,0.2),(0.2,0.8),(0.8,0.2),(0.8,0.8)],6:[(0.15,0.2),(0.2,0.8),(0.5,0.5),(0.8,0.2),(0.75,0.8),(0.5,0.2)],9:[(x,y) for x in (0.2,0.5,0.8) for y in (0.2,0.5,0.8)],16:[(x,y) for x in (0.15,0.38,0.62,0.85) for y in (0.15,0.38,0.62,0.85)]}
    pts=presets.get(count)
    if pts is None:
        n=int(np.ceil(np.sqrt(count))); vals=np.linspace(.15,.85,n); pts=[(float(x),float(y)) for x in vals for y in vals][:count]
    return np.array(pts,float)


def _sample_field(field, side, sensors, times_index, noise, rng):
    idx=np.searchsorted(side,sensors[:,0]), np.searchsorted(side,sensors[:,1])
    vals=field[times_index][:, idx[1], idx[0]]
    sigma=noise*max(float(np.ptp(vals)),1e-6)
    return vals+rng.normal(0.,sigma,vals.shape), sigma


def _idw(side, sensors, values, power=2):
    gx,gy=np.meshgrid(side,side,indexing='xy')
    out=np.empty((values.shape[0],side.size,side.size),float)
    dist=np.sqrt((gx[None,:,:]-sensors[:,0,None,None])**2+(gy[None,:,:]-sensors[:,1,None,None])**2)
    w=1/np.maximum(dist,1e-6)**power
    w/=w.sum(axis=0,keepdims=True)
    for i in range(values.shape[0]):
        out[i]=(w*values[i,:,None,None]).sum(axis=0)
    return out


def _fit_alpha_plate(observed,sensors,side,times_idx,times,mode='pinn'):
    grid=np.linspace(.03,.15,49)
    losses=[]
    for a in grid:
        field=_plate_pinn(a,side,times) if mode=='pinn' else _plate_exact(a,side,times)
        idx=np.searchsorted(side,sensors[:,0]), np.searchsorted(side,sensors[:,1])
        pred=field[times_idx][:, idx[1], idx[0]]
        losses.append(float(np.mean((pred-observed)**2)))
    k=int(np.argmin(losses))
    a,b=grid[max(0,k-1)],grid[min(len(grid)-1,k+1)]
    def obj(alpha):
        field=_plate_pinn(alpha,side,times) if mode=='pinn' else _plate_exact(alpha,side,times)
        idx=np.searchsorted(side,sensors[:,0]), np.searchsorted(side,sensors[:,1])
        pred=field[times_idx][:, idx[1], idx[0]]
        return float(np.mean((pred-observed)**2))
    est=float(grid[k])
    if b>a:
        opt=minimize_scalar(obj,bounds=(a,b),method='bounded',options={'xatol':1e-6})
        if opt.fun<losses[k]: est=float(opt.x)
    return est, grid, losses




def run_plate_sparse(alpha=.09, amplitude=80., ambient=20., sensors=9, noise=.01, seed=2026, resolution=25, frames=21):
    side=np.linspace(0,1,resolution); times=np.linspace(0,1,frames)
    exact=_plate_exact(alpha,side,times)
    rng=np.random.default_rng(seed)
    sensor_xy=side[np.abs(side[None,None,:]-_sensor_layout(sensors)[:,:,None]).argmin(axis=2)]
    train_idx=np.arange(frames)%3!=2
    train_times=np.where(train_idx)[0]
    hold_times=np.where(~train_idx)[0]
    observed,sigma=_sample_field(exact,side,sensor_xy,train_times,noise,rng)
    tic=time.perf_counter(); alpha_pinn, grid, loss_pinn=_fit_alpha_plate(observed,sensor_xy,side,train_times,times,'pinn'); t_pinn=1000*(time.perf_counter()-tic)
    tic=time.perf_counter(); alpha_exact, _, loss_exact=_fit_alpha_plate(observed,sensor_xy,side,train_times,times,'exact'); t_exact=1000*(time.perf_counter()-tic)
    pinn=_plate_pinn(alpha_pinn,side,times)
    classical=_plate_exact(alpha_exact,side,times)
    idx=np.searchsorted(side,sensor_xy[:,0]), np.searchsorted(side,sensor_xy[:,1])

    tic=time.perf_counter()
    full_sensor=np.empty((frames,sensors),float)
    for j in range(sensors):
        full_sensor[:,j]=PchipInterpolator(times[train_times],observed[:,j],extrapolate=True)(times)
    idw_full=_idw(side,sensor_xy,full_sensor)
    t_idw=1000*(time.perf_counter()-tic)
    methods=[]
    for name,field,est,ms in [('PINN inverse',pinn,alpha_pinn,t_pinn),('Classical inverse',classical,alpha_exact,t_exact),('IDW only',idw_full,None,t_idw)]:
        methods.append({'method':name,'field_rmse_c':float(amplitude*np.sqrt(np.mean((field-exact)**2))),'max_error_c':float(amplitude*np.max(np.abs(field-exact))),'alpha_estimated':None if est is None else float(est),'alpha_error_percent':None if est is None else 100*abs(est-alpha)/alpha,'time_ms':float(ms)})
    sensor_curve=[]
    for count in [4,6,9,16]:
        sxy=side[np.abs(side[None,None,:]-_sensor_layout(count)[:,:,None]).argmin(axis=2)]
        obs,_=_sample_field(exact,side,sxy,train_times,noise,np.random.default_rng(seed))
        a1,_,_=_fit_alpha_plate(obs,sxy,side,train_times,times,'pinn'); p1=_plate_pinn(a1,side,times)
        a2,_,_=_fit_alpha_plate(obs,sxy,side,train_times,times,'exact'); p2=_plate_exact(a2,side,times)
        full=np.empty((frames,count),float)
        for j in range(count): full[:,j]=PchipInterpolator(times[train_times],obs[:,j],extrapolate=True)(times)
        p3=_idw(side,sxy,full)
        for name,field in [('PINN inverse',p1),('Classical inverse',p2),('IDW only',p3)]:
            sensor_curve.append({'count':count,'method':name,'field_rmse_c':float(amplitude*np.sqrt(np.mean((field-exact)**2)))})
    noise_curve=[]
    for noi in [0,.005,.01,.02,.05]:
        obs,_=_sample_field(exact,side,sensor_xy,train_times,noi,np.random.default_rng(seed))
        a1,_,_=_fit_alpha_plate(obs,sensor_xy,side,train_times,times,'pinn'); p1=_plate_pinn(a1,side,times)
        a2,_,_=_fit_alpha_plate(obs,sensor_xy,side,train_times,times,'exact'); p2=_plate_exact(a2,side,times)
        full=np.empty((frames,sensors),float)
        for j in range(sensors): full[:,j]=PchipInterpolator(times[train_times],obs[:,j],extrapolate=True)(times)
        p3=_idw(side,sensor_xy,full)
        for name,field,est in [('PINN inverse',p1,a1),('Classical inverse',p2,a2),('IDW only',p3,None)]:
            noise_curve.append({'noise':noi,'method':name,'field_rmse_c':float(amplitude*np.sqrt(np.mean((field-exact)**2))),'alpha_error_percent':None if est is None else 100*abs(est-alpha)/alpha})
    mid=frames//2
    return {
        'kind':'plate_sparse','settings':{'noise':noise,'seed':seed,'sensors':sensors,'resolution':resolution,'frames':frames},'title':'Thermal plate — sparse sensors and unknown diffusivity','notes':'Synthetic inverse PDE benchmark. Sparse sensors are sampled from the analytic reference field. The PINN version uses a pretrained PDE surrogate inside parameter identification; the classical inverse uses the analytical field directly.',
        'true':{'alpha':alpha,'amplitude':amplitude,'ambient':ambient},'sigma':float(amplitude*sigma),'times':times.tolist(),'side':side.tolist(),'sensor_xy':sensor_xy.tolist(),'train_times':train_times.tolist(),'hold_times':hold_times.tolist(),
        'observed':(ambient+amplitude*observed).tolist(),
        'exact_mid':(ambient+amplitude*exact[mid]).round(5).tolist(),
        'pinn_mid':(ambient+amplitude*pinn[mid]).round(5).tolist(),
        'classical_mid':(ambient+amplitude*classical[mid]).round(5).tolist(),
        'idw_mid':(ambient+amplitude*idw_full[mid]).round(5).tolist(),
        'methods':methods,'sensor_curve':sensor_curve,'noise_curve':noise_curve,
        'profile':{'alpha':grid.tolist(),'pinn':[float(x) for x in loss_pinn],'classical':[float(x) for x in loss_exact]},
    }
