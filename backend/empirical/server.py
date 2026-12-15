from pathlib import Path
import json, re, threading, hashlib
from pydantic import Field
from .benchmark import read_record
from fastapi import FastAPI, HTTPException
from fastapi.responses import FileResponse
from pydantic import BaseModel
from lab.execution import serialized
from .benchmark import ROOT,LENGTHS,get_record,get_sample,run,save,split,live_results_root

app=FastAPI(title='PINN_LAB — empirical benchmark',version='1.0.0',docs_url=None,redoc_url=None)
lock=threading.Lock()

class Config(BaseModel):
    sample: bool=True
    custom_csv: str | None = Field(default=None,max_length=1000000)
    custom_length: float | None = Field(default=None,ge=.1,le=2.)
    sample_attempt: int=1
    length: int=1
    condition: int=1
    attempt: int=1
    seconds: float=6
    start_s: float=0
    mode: str='gap'
    fraction: float=.2
    epochs: int=1000
    seed: int=17
    weight: float=1.
    lr: float=.002
    collocation: int=256

@app.get('/')
def index():return {'interface':'Godot','status':'ok'}

@app.get('/api/health')
def health():return {'status':'ok','module':'empirical','models_implemented':['pendulum']}

@app.get('/api/runs')
def runs():
    return [{'id':p.parent.name,'report':json.loads(p.read_text())} for p in sorted([*(ROOT/'results').glob('*/report.json'),*live_results_root().glob('*/report.json')],reverse=True)]

@app.get('/api/runs/{rid}/{name}')
def runfile(rid:str,name:str):
    if not re.fullmatch(r'\d{8}-\d{6}-[0-9a-f]{8}',rid) or name not in ('report.json','predictions.csv'):raise HTTPException(404)
    p=live_results_root()/rid/name
    if not p.is_file(): p=ROOT/'results'/rid/name
    if not p.is_file():raise HTTPException(404)
    return FileResponse(p,filename=name)

@app.get('/api/runs/{rid}')
def previous(rid:str):
    if not re.fullmatch(r'\d{8}-\d{6}-[0-9a-f]{8}',rid):raise HTTPException(404)
    import pandas as pd
    p=live_results_root()/rid
    if not p.is_dir(): p=ROOT/'results'/rid
    if not (p/'report.json').is_file():raise HTTPException(404)
    return {'id':rid,'report':json.loads((p/'report.json').read_text()),'predictions':pd.read_csv(p/'predictions.csv').to_dict(orient='list')}

def load_experiment_record(c: Config):
    if c.custom_csv is not None:
        if c.custom_length is None: raise ValueError("custom_length_required")
        raw=c.custom_csv.encode("utf-8"); df=read_record(raw)
        if len(df)>20000: raise ValueError("too_many_measurements")
        origin=float(df.time.iloc[0]); df.time-=origin; L=c.custom_length
        meta={"record":"custom_observations.csv","source":"user-provided CSV","origin":"user-provided observations; provenance not independently verified","sha256":hashlib.sha256(raw).hexdigest(),"rows":len(df),"original_time_origin":origin}
    elif c.sample: df,meta=get_sample(c.sample_attempt); L=LENGTHS[0]
    else: df,meta=get_record(c.length,c.condition,c.attempt); L=LENGTHS[c.length-1]
    return df, meta, L


@app.post('/api/preview')
@serialized
def preview(c: Config):
    """Return the same available observations as the requested experiment, never held-out values."""
    try:
        if not (0 <= c.start_s < 60 and 0 < c.seconds <= 20 and .05 <= c.fraction <= .9 and 0 <= c.seed < 2**31):
            raise ValueError('Parameters outside allowed ranges')
        df,meta,L=load_experiment_record(c)
        sub=df[(df.time>=c.start_s-1e-8)&(df.time<=c.start_s+c.seconds+1e-8)]
        if c.start_s+c.seconds>float(df.time.iloc[-1])+1e-6 or len(sub)<30:
            raise ValueError('Invalid recording window')
        t=sub.time.to_numpy()-sub.time.iloc[0]
        train,test=split(t,c.mode,c.fraction,c.seed)
        return {'model':'pendulum','record':meta,'length_m':L,'t':t[train].tolist(),'observed':sub.angle.to_numpy()[train].tolist(),'available':len(train),'held_out':len(test),'window':[0.,float(t[-1])]}
    except Exception as exc:
        raise HTTPException(400,str(exc)) from exc


@app.post('/api/experiment')
@serialized
def experiment(c:Config):
    if not lock.acquire(blocking=False):raise HTTPException(409,'Another experiment is running')
    try:
        df,meta,L=load_experiment_record(c)
        report,pred=run(df,meta,L,seconds=c.seconds,start_s=c.start_s,mode=c.mode,fraction=c.fraction,epochs=c.epochs,seed=c.seed,weight=c.weight,lr=c.lr,collocation=c.collocation)
        folder=save(report,pred)
        return {'id':folder.name,'report':report,'predictions':pred.to_dict(orient='list')}
    except Exception as e:raise HTTPException(400,str(e)) from e
    finally:lock.release()
