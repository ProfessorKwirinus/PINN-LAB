import numpy as np
from .scientific import measurement_interval, diagnostics, schema


def evaluate(model, trace, experiment, uncertainty):
    spec = schema(model)
    t = np.asarray(trace['t'], dtype=float)
    values = np.asarray(trace['pinn'], dtype=float)
    coords = np.asarray(experiment['coords'], dtype=float)
    y = np.asarray(experiment['observed'], dtype=float)
    hold = np.asarray(experiment.get('holdout', [False] * len(y)), dtype=bool)
    if t.ndim != 1 or len(t) < 2 or not np.isfinite(t).all() or np.any(np.diff(t) <= 0):
        raise ValueError('Invalid simulation time grid')
    if values.shape[0] != len(t) or not np.isfinite(values).all():
        raise ValueError('Invalid simulation values')
    if not len(y) or len(y) > 100000 or coords.shape != (len(y), 3 if model == 'plate' else 2) or hold.shape != y.shape or not np.isfinite(coords).all() or not np.isfinite(y).all():
        raise ValueError('Invalid experimental observations')
    if model == 'plate':
        if values.ndim != 3 or min(values.shape[1:]) < 2 or np.any(coords[:,1:] < 0) or np.any(coords[:,1:] > 1):
            raise ValueError('Invalid plate sensor coordinates')
        keys = [f'{x:.9g},{z:.9g}' for _, x, z in coords]
    else:
        if values.ndim != 2 or np.any(coords[:,1] != coords[:,1].astype(int)) or np.any(coords[:,1] < 0) or np.any(coords[:,1] >= min(values.shape[1],len(spec['channels']))):
            raise ValueError('Invalid observation channel')
        keys = [str(int(c)) for c in coords[:,1]]
    intervals = measurement_interval(y, uncertainty)
    eligible = (coords[:,0] >= t[0]-1e-10) & (coords[:,0] <= t[-1]+1e-10)
    predicted = np.full(len(y), np.nan)
    groups = {}
    for key in dict.fromkeys(keys):
        select = np.asarray([k == key for k in keys])
        if model == 'plate':
            x,z = coords[np.flatnonzero(select)[0],1:]
            ix = x*(values.shape[2]-1); iz = z*(values.shape[1]-1)
            a,b = int(ix),int(iz); c,d = min(a+1,values.shape[2]-1),min(b+1,values.shape[1]-1)
            fx,fz = ix-a,iz-b
            line = (1-fz)*((1-fx)*values[:,b,a]+fx*values[:,b,c])+fz*((1-fx)*values[:,d,a]+fx*values[:,d,c])
        else:
            line = values[:,int(key)]
        ok = select & eligible
        predicted[ok] = np.interp(coords[ok,0],t,line)
        groups[key] = {'trace':line.tolist(), 'indices':np.flatnonzero(select).tolist(), 'metrics':diagnostics(y[ok],predicted[ok],hold[ok],None if intervals is None else intervals[ok]), 'excluded':int((select & ~eligible).sum())}
    residual = predicted-y
    inside = [None if not good or intervals is None else bool(abs(residual[i]) <= intervals[i]) for i,good in enumerate(eligible)]
    return {'model':model,'t':t.tolist(),'coords':coords.tolist(),'observed':y.tolist(),'holdout':hold.tolist(),'predicted':[float(v) if good else None for v,good in zip(predicted,eligible)],'residual':[float(v) if good else None for v,good in zip(residual,eligible)],'interval':None if intervals is None else intervals.tolist(),'inside':inside,'groups':groups,'excluded':int((~eligible).sum()),'uncertainty':uncertainty,'interpolation':'linear time; bilinear spatial interpolation for plate; no extrapolation'}
