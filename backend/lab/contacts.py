"""Hybrid PINN flight + event-resolved rigid contacts (2D basketball)."""
import math
import time

import numpy as np
import torch

from .physics import parameters, initial, energy, scale, SPECS
from .parametric import network

RADIUS = .12
HOOP_X = 6.1
DT = .01
EPS = 1e-6


def obstacles():
    x = HOOP_X
    return [
        ("backboard", "box", (x-.015, 2.825, x+.065, 3.815), .82),
        ("rim_front", "circle", (x-.58, 3.05, .024), .72),
        ("rim_back", "circle", (x-.10, 3.05, .024), .72),
        ("rim_mount", "box", (x-.10, 3.005, x, 3.095), .72),
        ("support", "box", (x+1.025, .14, x+1.175, 2.8), .6),
        ("base", "box", (x+.65, 0., x+1.55, .14), .55),
        ("arm", "capsule", (x+1.1, 2.8, x+.12, 3.25, .061), .6),
    ]


def swept_circle(a, d, center, radius):
    q = a-center
    aa = float(d@d)
    if aa < 1e-18:
        return None
    bb = float(q@d)
    cc = float(q@q)-radius**2
    disc = bb*bb-aa*cc
    if disc < 0:
        return None
    fraction = (-bb-math.sqrt(disc))/aa
    if not -1e-7 <= fraction <= 1+1e-7:
        return None
    n = q+max(0.,fraction)*d
    n /= max(np.linalg.norm(n), 1e-12)
    if d@n >= -1e-10:
        return None
    return max(0.,fraction), n


def swept_box(a, d, bounds, r):
    x0, y0, x1, y1 = bounds
    hits = []
    for axis, low, high, side_low, side_high in [(0,x0,x1,y0,y1),(1,y0,y1,x0,x1)]:
        for edge, sign in [(low-r,-1.),(high+r,1.)]:
            if d[axis]*sign >= -1e-12:
                continue
            f=(edge-a[axis])/d[axis]
            other=a[1-axis]+f*d[1-axis]
            if -1e-7 <= f <= 1+1e-7 and side_low-EPS<=other<=side_high+EPS:
                normal=np.zeros(2)
                normal[axis]=sign
                hits.append((max(0.,f),normal))
    for x in (x0,x1):
        for y in (y0,y1):
            h=swept_circle(a,d,np.array([x,y]),r)
            if h is not None: hits.append(h)
    return min(hits,key=lambda h:h[0]) if hits else None


def first_hit(a, b, rolling=False):
    d=b-a
    hits=[]
    if not rolling and d[1]<-1e-12 and a[1]>=RADIUS-EPS:
        f=(RADIUS-a[1])/d[1]
        if -1e-7<=f<=1+1e-7: hits.append((max(0.,f),np.array([0.,1.]),"floor",.72))
    for name,kind,shape,e in obstacles():
        if kind=="box":
            hit=swept_box(a,d,shape,RADIUS)
        elif kind=="circle":
            hit=swept_circle(a,d,np.array(shape[:2]),RADIUS+shape[2])
        else:
            u=np.array(shape[:2]); v=np.array(shape[2:4]); radius=shape[4]+RADIUS
            length=np.linalg.norm(v-u); axis=(v-u)/length
            basis=np.stack((axis,[-axis[1],axis[0]]))
            local_a=basis@(a-u); local_d=basis@d
            cap=swept_box(local_a,local_d,(0.,0.,length,0.),radius)
            hit=(cap[0],basis.T@cap[1]) if cap is not None else None
        if hit is not None: hits.append((*hit,name,e))
    return min(hits,key=lambda h:h[0]) if hits else None


def clearance(point):
    """Minimum signed clearance of the ball from the modeled rigid geometry."""
    a=np.asarray(point,dtype=float)
    distances=[a[1]-RADIUS]
    for _,kind,shape,_ in obstacles():
        if kind=="box":
            lo=np.array(shape[:2]); hi=np.array(shape[2:]); q=np.maximum(lo-a,a-hi)
            distance=np.linalg.norm(np.maximum(q,0.))+min(float(np.max(q)),0.)
        elif kind=="circle":
            distance=np.linalg.norm(a-np.array(shape[:2]))-shape[2]
        else:
            u=np.array(shape[:2]); v=np.array(shape[2:4]); d=v-u
            distance=np.linalg.norm(a-u-np.clip((a-u)@d/(d@d),0.,1.)*d)-shape[4]
        distances.append(float(distance)-RADIUS)
    return min(distances)


def simulate(p, t, advance):
    state=initial("projectile",p)
    states=[state.copy()]; events=[]; rolling=False; clock=0.
    for end in t[1:]:
        while clock < end-1e-10:
            h=min(DT,end-clock)
            left=h
            for _ in range(12):
                if left<1e-10: break
                if rolling:
                    v=state[2]; moving=min(left,abs(v)/1.1)
                    candidate=state.copy()
                    candidate[0]+=v*moving-.5*math.copysign(1.1,v)*moving**2
                    candidate[2]=math.copysign(max(0.,abs(v)-1.1*left),v)
                else:
                    candidate=advance(state,left)
                hit=first_hit(state[:2],candidate[:2],rolling)
                if hit is None:
                    state=candidate
                    if rolling: state[1]=RADIUS; state[3]=0.
                    elif state[1]<RADIUS-1e-5: raise RuntimeError("Unresolved floor collision")
                    left=0.
                    break
                f,n,kind,e=hit
                used=min(left,max(0.,f*left))
                incoming=(advance(state,used)[2:] if not rolling else state[2:].copy())
                point=state[:2]+f*(candidate[:2]-state[:2])
                vn=float(incoming@n)
                outgoing=incoming-(1+e)*min(0.,vn)*n
                if kind=="floor":
                    outgoing[0]*=.8
                    if outgoing[1]<.35:
                        outgoing[1]=0.
                        rolling=True
                    point[1]=RADIUS
                elif rolling:
                    outgoing[1]=0.
                if rolling:
                    point[1]=RADIUS
                else:
                    point+=n*EPS
                events.append({"time":float(clock+h-left+used),"object":kind,"position":point.tolist(),"normal":n.tolist(),"incoming_velocity":incoming.tolist(),"outgoing_velocity":outgoing.tolist(),"specific_impulse":float(np.linalg.norm(outgoing-incoming))})
                state=np.r_[point,outgoing]
                left-=used
            else:
                raise RuntimeError("Contact event limit exceeded")
            clock+=h
        states.append(state.copy())
    return np.array(states),events


def evaluate_contacts(supplied, path=None, frames=481, horizon=8., net_override=None):
    p=parameters("projectile",supplied)
    net,meta=network("projectile",path)
    if net_override is not None: net=net_override
    t=np.linspace(0,horizon,frames)
    features=torch.tensor([[p["gravity"]/20]],dtype=torch.float32)
    def learned(y,h):
        if h<=1e-10: return y.copy()
        with torch.inference_mode():
            return net(torch.from_numpy((y[None,:]/20).astype(np.float32)),features,torch.tensor([[h]],dtype=torch.float32))[0].numpy().astype(float)*20
    def analytical(y,h):
        return y+np.array([h*y[2],h*y[3]-.5*p["gravity"]*h*h,0.,-h*p["gravity"]])
    start=time.perf_counter(); pred,events_pinn=simulate(p,t,learned); infer=time.perf_counter()-start
    start=time.perf_counter(); ref,events_ref=simulate(p,t,analytical); ref_time=time.perf_counter()-start
    sc=scale("projectile",p); delta=(pred-ref)/sc
    metrics={"relative_l2":float(np.linalg.norm(delta)/max(np.linalg.norm(ref/sc),1e-12)),"scaled_rmse":float(np.sqrt(np.mean(delta**2))),"scaled_max_abs":float(abs(delta).max()),"rmse_by_state":np.sqrt(np.mean((pred-ref)**2,axis=0)).tolist(),"residual_mse":meta["local_residual_mse"],"train_seconds":meta["seconds"],"reference_seconds":ref_time,"inference_seconds":infer,"final_loss":meta["loss"][-1]}
    same_sequence=[e["object"] for e in events_pinn]==[e["object"] for e in events_ref]
    metrics["position_rmse_m"]=float(np.sqrt(np.mean(np.sum((pred[:,:2]-ref[:,:2])**2,axis=1))))
    metrics["contact_time_max_error_s"]=max((abs(a["time"]-b["time"]) for a,b in zip(events_pinn,events_ref)),default=0.) if same_sequence else None
    return {"model":"projectile","params":p,"epochs":meta["steps"],"seed":meta["seed"],"t":t.tolist(),"x":[],"reference":ref.tolist(),"pinn":pred.tolist(),"loss":meta["loss"],"metrics":metrics,"energy_ref":energy("projectile",p,ref).tolist(),"energy_pinn":energy("projectile",p,pred).tolist(),"labels":SPECS["projectile"].labels,"method":"parametric","training":{k:v for k,v in meta.items() if k!="loss"},"contacts":{"radius":RADIUS,"hoop_x":HOOP_X,"pinn":events_pinn,"reference":events_ref,"solver_step_seconds":DT,"same_sequence":same_sequence}}
