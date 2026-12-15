"""Controlled physics-only benchmarks; never label numerical targets as measurements."""
import math,time
from pathlib import Path
import numpy as np
import torch
from scipy.integrate import solve_ivp
from .physics import SPECS, parameters, duration, reference, initial, rhs, scale, heat_rate
from .parametric import Flow, network, predict_states, normalize, SECOND_ORDER
from .plate import evaluate_plate, PATH as PLATE_PATH, PlatePINN

class ZeroCorrection(Flow):
    def correction(self,y,p,h): return torch.zeros_like(y)

def timed(fn, repeats):
    fn()
    samples=[]
    for _ in range(repeats):
        t=time.perf_counter(); value=fn(); samples.append(1000*(time.perf_counter()-t))
    return value, float(np.median(samples)), samples

def modal(model,p,t,y):
    if model not in ('heat','wave'): return y
    return p['amplitude']*y[:,0:1]*np.sin(np.pi*np.linspace(0,1,65)[None,:])+(p['ambient'] if model=='heat' else 0)

def physical_rhs(model,p):
    if model=='heat': return lambda y: -heat_rate(p)*np.pi**2*y
    if model=='wave': return lambda y: np.array([y[1],-(np.pi*p['wave_speed'])**2*y[0]])
    return lambda y: rhs(model,p,y,np.stack,np.sin)

def classic_initial(model,p):
    if model=='heat':return np.array([1.])
    if model=='wave':return np.array([1.,0.])
    return initial(model,p)

def fixed_rk4(model,p,t,step):
    fun=physical_rhs(model,p); y=classic_initial(model,p); rows=[y.copy()]; steps=0
    for dt in np.diff(t):
        n=max(1,math.ceil(dt/step)); h=dt/n
        for _ in range(n):
            k1=fun(y);k2=fun(y+h*k1/2);k3=fun(y+h*k2/2);k4=fun(y+h*k3);y=y+h*(k1+2*k2+2*k3+k4)/6
        steps+=n;rows.append(y.copy())
    return modal(model,p,t,np.array(rows)),steps

def closed_form(model,p,t):
    if model=='projectile':
        x,y,vx,vy=initial(model,p);g=p['gravity'];return np.column_stack([x+vx*t,y+vy*t-g*t*t/2,np.full_like(t,vx),vy-g*t])
    if model=='oscillator':
        beta=p['damping']/(2*p['mass']); omega2=p['stiffness']/p['mass']; discr=omega2-beta*beta; a=p['amplitude']; e=np.exp(-beta*t)
        if abs(discr)<1e-12:
            return np.column_stack([a*e*(1+beta*t),-a*e*omega2*t])
        w=math.sqrt(abs(discr)); co,si=(np.cos(w*t),np.sin(w*t)) if discr>0 else (np.cosh(w*t),np.sinh(w*t))
        return np.column_stack([a*e*(co+beta*si/w),-a*e*omega2*si/w])
    if model=='circuit':
        return (p['voltage']+(initial(model,p)[0]-p['voltage'])*np.exp(-t/(p['resistance']*p['capacitance'])))[:,None]
    if model=='heat':return modal(model,p,t,np.exp(-heat_rate(p)*np.pi**2*t)[:,None])
    if model=='wave':return modal(model,p,t,np.cos(np.pi*p['wave_speed']*t)[:,None])
    raise ValueError('No closed-form comparator selected')

def adaptive(model,p,t,rtol):
    sol=solve_ivp(lambda _,y:physical_rhs(model,p)(y),(0,float(t[-1])),classic_initial(model,p),t_eval=t,rtol=rtol,atol=rtol/100,method='RK45')
    if not sol.success:raise RuntimeError(sol.message)
    return modal(model,p,t,sol.y.T),int(sol.nfev)

def metrics(y,ref,sc,ambient=0.):
    d=(y-ref)/sc; base=(ref-ambient)/sc
    return float(100*np.linalg.norm(d)/max(np.linalg.norm(base),1e-15)),float(np.sqrt(np.mean(d*d)))

def convergence_rk4(model,p):
    """Same physical parameters and observation grid; refine the RK4 internal step."""
    t=np.linspace(0,duration(model,p),41)
    x=np.linspace(0,1,65) if model in ('heat','wave') else None
    ref=reference(model,p,t,x)
    sc=p['amplitude'] if x is not None else scale(model,p)
    ambient=p['ambient'] if model=='heat' else 0.
    rows=[]
    for n in (1,2,4,8,16):

        cap=float(t[-1])/(40*n)*(1+1e-10)
        y,work=fixed_rk4(model,p,t,cap)
        if np.isfinite(y).all():
            l2,rmse=metrics(y,ref,sc,ambient)
            rows.append({'max_step_s':float(np.max(np.diff(t)))/n,'steps':int(work),'l2_percent':l2,'scaled_rmse':rmse})
    return rows


def compare_numeric(model,supplied,frames=121,repeats=3,rtol=1e-6):
    if not 41<=frames<=481 or not 1<=repeats<=5 or not 1e-9<=rtol<=1e-3:raise ValueError('Invalid benchmark settings')
    torch.set_num_threads(1)
    p=parameters(model,supplied);net,meta=network(model);zero=ZeroCorrection(model).eval();t=np.linspace(0,duration(model,p),frames)
    x=np.linspace(0,1,65) if model in ('heat','wave') else None
    ref=reference(model,p,t,x);sc=p['amplitude'] if x is not None else scale(model,p);ambient=p['ambient'] if model=='heat' else 0.
    unit=normalize(model,p)[2];step=net.step/unit


    methods=[('Hybrid PINN',lambda: (modal(model,p,t,predict_states(model,p,t,net)),None)),('Taylor (no NN)',lambda:(modal(model,p,t,predict_states(model,p,t,zero)),None)),('RK4',lambda:fixed_rk4(model,p,t,step)),('RK45',lambda:adaptive(model,p,t,rtol))]
    if model in ('projectile','oscillator','circuit','heat','wave'):methods.append(('Analytic formula',lambda:(closed_form(model,p,t),None)))
    rows=[];traces={}
    channel=32 if x is not None else (1 if model=='projectile' else 0)
    for name,fn in methods:
        try:
            (y,work),ms,raw=timed(fn,repeats)
            if not np.isfinite(y).all():raise RuntimeError('Nonfinite solution')
            l2,rmse=metrics(y,ref,sc,ambient);err=np.sqrt(np.mean(((y-ref)/sc)**2,axis=1))
            rows.append({'method':name,'l2_percent':l2,'scaled_rmse':rmse,'median_ms':ms,'timings_ms':raw,'work_count':work,'status':'ok'})
            traces[name]={'value':y[:,channel].tolist(),'scaled_error':err.tolist()}
        except (RuntimeError,ValueError,OverflowError,FloatingPointError) as e:rows.append({'method':name,'status':'failed','reason':str(e)})
    return {'model':model,'params':p,'mode':'numerical verification; no empirical observations','reference_kind':'analytic modal solution' if x is not None else 'DOP853 rtol=1e-11, atol=1e-12','frames':frames,'repeats':repeats,'rk45_rtol':rtol,'nominal_rk4_max_step':step,'convergence':convergence_rk4(model,p),'training_seconds_recorded':meta['seconds'],'t':t.tolist(),'channel':('T at midpoint (°C)' if model=='heat' else 'u at midpoint (m)' if model=='wave' else SPECS[model].labels[channel]),'reference':ref[:,channel].tolist(),'methods':rows,'traces':traces,'caveat':'Timing excludes model load, includes computation of identical output arrays; not equal work. Neural orbit/drag uses adaptive local step cap. Checkpoint is the bundled frozen checkpoint, not user overrides.'}

def convergence_ftcs(alpha):
    """Independent spatial-grid refinement with a stable explicit time step."""
    rows=[]
    for n in (9,13,17,25,33):
        side=np.linspace(0,1,n); x,y=np.meshgrid(side,side); dx=1/(n-1)
        u=np.sin(np.pi*x)*np.sin(np.pi*y)+.35*np.sin(2*np.pi*x)*np.sin(np.pi*y)
        u[[0,-1],:]=0; u[:,[0,-1]]=0
        steps=math.ceil(alpha/(.24*dx*dx)); dt=1/steps; ratio=alpha*dt/(dx*dx)
        for _ in range(steps):
            v=u.copy(); v[1:-1,1:-1]=u[1:-1,1:-1]+ratio*(u[:-2,1:-1]+u[2:,1:-1]+u[1:-1,:-2]+u[1:-1,2:]-4*u[1:-1,1:-1]); u=v
        exact=np.sin(np.pi*x)*np.sin(np.pi*y)*np.exp(-2*np.pi**2*alpha)+.35*np.sin(2*np.pi*x)*np.sin(np.pi*y)*np.exp(-5*np.pi**2*alpha)
        l2,rmse=metrics(u,exact,1.)
        rows.append({'resolution':n,'dx':dx,'time_steps':steps,'cell_updates':steps*(n-2)**2,'l2_percent':l2,'scaled_rmse':rmse})
    return rows

def plate_numeric(alpha=.09,amplitude=80.,ambient=20.,resolution=25,frames=41,repeats=3):
    if not(.03<=alpha<=.15 and 20<=amplitude<=120 and 10<=ambient<=35 and 9<=resolution<=51 and 11<=frames<=81 and 1<=repeats<=5):raise ValueError('Invalid plate settings')
    torch.set_num_threads(1)
    saved=torch.load(PLATE_PATH,map_location='cpu',weights_only=True);net=PlatePINN();net.load_state_dict(saved['state_dict']);net.eval()
    side=np.linspace(0,1,resolution);t=np.linspace(0,1,frames);tt,yy,xx=np.meshgrid(t,side,side,indexing='ij');q=torch.from_numpy(np.stack([xx,yy,tt,np.full_like(xx,alpha)],-1).reshape(-1,4)).float()
    def exact():return np.sin(np.pi*xx)*np.sin(np.pi*yy)*np.exp(-2*np.pi**2*alpha*tt)+.35*np.sin(2*np.pi*xx)*np.sin(np.pi*yy)*np.exp(-5*np.pi**2*alpha*tt)
    ref=exact()
    def pinn():
        with torch.inference_mode():return net(q).numpy().reshape(ref.shape)
    def fd():
        u=ref[0].copy();u[[0,-1],:]=0;u[:,[0,-1]]=0;out=[u.copy()];dx=side[1]-side[0]
        for dt in np.diff(t):
            n=max(1,math.ceil(dt/(.24*dx*dx/alpha)));r=alpha*(dt/n)/(dx*dx)
            for _ in range(n):
                v=u.copy();v[1:-1,1:-1]=u[1:-1,1:-1]+r*(u[:-2,1:-1]+u[2:,1:-1]+u[1:-1,:-2]+u[1:-1,2:]-4*u[1:-1,1:-1]);u=v
            out.append(u.copy())
        return np.array(out)
    rows=[];traces={};fields={};j=resolution//2
    for name,fn in [('Direct PINN',pinn),('Finite difference FTCS',fd),('Analytic formula',exact)]:
        y,ms,raw=timed(fn,repeats);l2,rmse=metrics(y,ref,1.);rows.append({'method':name,'l2_percent':l2,'scaled_rmse':rmse,'median_ms':ms,'timings_ms':raw,'status':'ok'});traces[name]={'value':(ambient+amplitude*y[:,j,j]).tolist(),'scaled_error':np.sqrt(np.mean((y-ref)**2,axis=(1,2))).tolist()};fields[name]=(ambient+amplitude*y).tolist()
    return {'model':'plate2d','params':{'alpha':alpha,'amplitude':amplitude,'ambient':ambient},'mode':'numerical verification; no empirical observations','reference_kind':'analytic two-mode solution; formula identical to reference by construction','spatial_convergence':convergence_ftcs(alpha),'frames':frames,'repeats':repeats,'training_seconds_recorded':saved['metadata']['seconds'],'t':t.tolist(),'channel':'T center (°C)','reference':(ambient+amplitude*ref[:,j,j]).tolist(),'methods':rows,'traces':traces,'side':side.tolist(),'fields':fields,'reference_field':(ambient+amplitude*ref).tolist(),'caveat':'FTCS uses stable substeps (r ≤ 0.24); PINN inference and analytic formula evaluate identical space-time grid. Model load excluded. Analytic solution is exact for prescribed two-mode case, not arbitrary boundary conditions.'}
