"""Post-pilot robustness audit on real held-out measurements.
Fixed alternatives: nonlinear ODE with effective length tolerance and Fourier ridge.
Neither model uses held-out target values to fit. No hyperparameter selection on the test.
"""
import json,time
import numpy as np
import pandas as pd
from scipy.optimize import least_squares
from scipy.integrate import solve_ivp
from .benchmark import ROOT,G,solve,get_sample,split


def alternatives(df,L,mode,fraction,seed):
    t=df.time.to_numpy()-df.time.iloc[0];y=df.angle.to_numpy();w=df.angular_velocity.to_numpy();idx,test=split(t,mode,fraction,seed)
    initial=(y[0],w[0]);scale=max(np.max(abs(y[idx])),.1);omega=np.sqrt(G/L)
    def fit_residual(z):
        pred=solve(t,tuple(z[3:]),z[2],z[0],z[1]);return np.r_[(pred[idx,0]-y[idx])/(scale*np.sqrt(len(idx))), (z[3]-initial[0])/scale, (z[4]-initial[1])/(scale*omega)]
    begin=time.perf_counter();r=least_squares(fit_residual,[.1,.01,L,*initial],bounds=([0,0,.8*L,-np.inf,-np.inf],[10,5,1.2*L,np.inf,np.inf]),max_nfev=150);fit_s=time.perf_counter()-begin
    pred=solve(t,tuple(r.x[3:]),r.x[2],r.x[0],r.x[1])[:,0]
    def metric(name,p,**kw):return {'method':name,'rmse_rad':float(np.sqrt(np.mean((p[test]-y[test])**2))),**kw}
    first=metric('ODE + effective length',pred,optimizer_success=bool(r.success),effective_length_m=float(r.x[2]),fit_s=fit_s)

    def features(t):
        phases=t[:,None]*omega*np.arange(1,5)[None,:];return np.column_stack((np.ones_like(t),2*t/df.time.iloc[-1]-1,np.sin(phases),np.cos(phases)))
    begin=time.perf_counter();X=features(t);d0=np.r_[0,2/t[-1],omega*np.arange(1,5),np.zeros(4)]
    A=np.vstack([X[idx]/(scale*np.sqrt(len(idx))),X[0]/scale,d0/(scale*omega),np.eye(X.shape[1])*np.sqrt(1e-6)]);b=np.r_[y[idx]/(scale*np.sqrt(len(idx))),initial[0]/scale,initial[1]/(scale*omega),np.zeros(X.shape[1])]
    beta=np.linalg.lstsq(A,b,rcond=None)[0];fit_s=time.perf_counter()-begin
    second=metric('Fourier ridge',X@beta,optimizer_success=True,effective_length_m=None,fit_s=fit_s)
    return [first,second]

def main():
    rows=[]
    for attempt in (1,3):
        df,meta=get_sample(attempt)
        for mode in ('gap','sparse','tail'):
            for seed in (17,29,41):
                for row in alternatives(df,.236,mode,.2,seed):rows.append({'attempt':attempt,'record':meta['record'],'mode':mode,'seed':seed,**row})
                print(attempt,mode,seed,flush=True)
    pd.DataFrame(rows).to_csv(ROOT/'strong_baseline_audit.csv',index=False)
if __name__=='__main__':main()
