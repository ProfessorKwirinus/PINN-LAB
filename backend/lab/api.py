import json
import csv
import os
import threading
import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from pathlib import Path
from fastapi import FastAPI, HTTPException
from fastapi.responses import Response
from pydantic import BaseModel, Field
from sqlalchemy import create_engine, String, Text, select
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column, Session
from .physics import SPECS, parameters
from .execution import serialized
from .training import run
from .parametric import evaluate, fit, validate, scenarios, WEIGHTS
from .research import compare, inverse
from .plate import evaluate_plate
from .contacts import evaluate_contacts

ROOT=Path(__file__).resolve().parents[2]
DATA=Path(os.environ.get("PINN_LAB_DATA",str(ROOT/"data")))
DATA.mkdir(parents=True,exist_ok=True)
engine=create_engine(f"sqlite:///{DATA/'experiments.sqlite3'}",connect_args={"check_same_thread":False})


class Base(DeclarativeBase):
    pass


class Experiment(Base):
    __tablename__="experiments"
    id: Mapped[str]=mapped_column(String(32),primary_key=True)
    model: Mapped[str]=mapped_column(String(20),index=True)
    created: Mapped[str]=mapped_column(String(40))
    result: Mapped[str]=mapped_column(Text)


Base.metadata.create_all(engine)
app=FastAPI(title="PINN Research Studio",version="1.0.0",docs_url=None,redoc_url=None)
jobs={}
lock=threading.Lock()
pool=ThreadPoolExecutor(max_workers=1)


class TrainRequest(BaseModel):
    model: str
    params: dict[str,float]=Field(default_factory=dict)
    epochs: int=Field(default=120,ge=20,le=400)
    seed: int=Field(default=42,ge=0,le=2**31-1)


class PredictRequest(BaseModel):
    model: str
    params: dict[str,float]=Field(default_factory=dict)
    save: bool=False
    contacts: bool=False


class SurrogateRequest(PredictRequest):
    steps: int=Field(default=650,ge=100,le=20000)
    batch: int=Field(default=2048,ge=256,le=16384)
    seed: int=Field(default=42,ge=0,le=2**31-1)


class SweepRequest(BaseModel):
    model: str
    count: int=Field(default=128,ge=8,le=1024)
    seed: int=Field(default=2026,ge=0,le=2**31-1)


def checkpoint(model):
    local=DATA/"surrogates"/f"{model}.pt"
    return local if local.is_file() else WEIGHTS/f"{model}.pt"


def record(job,result):
    with Session(engine) as db:
        db.add(Experiment(id=job,model=result["model"],created=datetime.now(timezone.utc).isoformat(),result=json.dumps(result,allow_nan=False)))
        db.commit()


@serialized
def work(job,req,p):
    def progress(fraction, loss):
        with lock:
            jobs[job].update(status="training",progress=float(fraction),loss=float(loss))
    try:
        result=run(req.model,p,req.epochs,req.seed,progress,DATA/f"{job}.pt")
        record(job,result)
        with lock:
            jobs[job].update(status="complete",progress=1.,loss=result["metrics"]["final_loss"])
    except Exception as exc:
        with lock:
            jobs[job].update(status="error",error=str(exc))


@app.get("/health")
def health():
    return {"status":"ok","trainer":"PyTorch CPU","version":"1.0.0","interface":"Godot","empirical":"/empirical/api/health"}


class CompareRequest(PredictRequest):
    parameter: str
    values: list[float] = Field(min_length=2, max_length=5)
    channel: int = Field(default=0, ge=0, le=64)


class InverseRequest(PredictRequest):
    noise: float = Field(default=.01, ge=0, le=.1)
    seed: int = Field(default=2026, ge=0, le=2**31-1)
    observations: list[list[float]] | None = None


class PlateRequest(BaseModel):
    alpha: float = Field(default=.09,ge=.03,le=.15)
    amplitude: float = Field(default=80,ge=20,le=120)
    ambient: float = Field(default=20,ge=10,le=35)


@app.post("/plate")
@serialized
def plate_endpoint(req: PlateRequest):
    try:
        return evaluate_plate(req.alpha,req.amplitude,req.ambient)
    except (ValueError,FileNotFoundError) as exc:
        raise HTTPException(422,str(exc)) from exc


@app.post("/compare")
@serialized
def compare_endpoint(req: CompareRequest):
    try:
        return compare(req.model, req.params, req.parameter, req.values, req.channel, checkpoint(req.model))
    except (ValueError, KeyError, FileNotFoundError) as exc:
        raise HTTPException(422,str(exc)) from exc


@app.post("/inverse")
@serialized
def inverse_endpoint(req: InverseRequest):
    try:
        return inverse(req.model, req.params, req.noise, req.seed, req.observations, checkpoint(req.model))
    except (ValueError, KeyError, FileNotFoundError) as exc:
        raise HTTPException(422,str(exc)) from exc


@app.get("/models")
def models():
    return {k:{"title":v.title,"equation":v.equation,"defaults":v.defaults,"limits":v.limits,"labels":v.labels} for k,v in SPECS.items()}


@app.post("/train",status_code=202)
def train(req:TrainRequest):
    try:
        p=parameters(req.model,req.params)
    except ValueError as exc:
        raise HTTPException(422,str(exc)) from exc
    with lock:
        if any(j["status"] in ("queued","training") for j in jobs.values()):
            raise HTTPException(409,"A training experiment is already running")
        job=uuid.uuid4().hex
        jobs[job]={"status":"queued","progress":0.,"loss":0.,"id":job}
    pool.submit(work,job,req,p)
    return {"id":job}


@app.post("/predict")
@serialized
def predict(req:PredictRequest):
    try:
        p=parameters(req.model,req.params)
        result=evaluate_contacts(p,checkpoint(req.model)) if req.model=="projectile" and req.contacts else evaluate(req.model,p,checkpoint(req.model))
        if req.save:
            record(uuid.uuid4().hex,result)
        return result
    except (ValueError,FileNotFoundError,RuntimeError) as exc:
        raise HTTPException(422,str(exc)) from exc


@serialized
def work_surrogate(job,req,p):
    def callback(step,total,loss):
        with lock:
            jobs[job].update(status="training",progress=step/total*.95,loss=loss)
    try:
        final=DATA/"surrogates"/f"{req.model}.pt"
        tmp=DATA/"surrogates"/f"{job}.pt"
        fit(req.model,req.steps,req.batch,req.seed,target=tmp,callback=callback)
        result=evaluate_contacts(p,tmp) if req.model=="projectile" and req.contacts else evaluate(req.model,p,tmp)
        cases=validate(req.model,16,req.seed+1984,tmp)
        result["validation"]={"count":len(cases),"max_percent":max(r["relative_l2_percent"] for r in cases),"median_percent":float(sorted(r["relative_l2_percent"] for r in cases)[len(cases)//2])}
        tmp.replace(final)
        record(job,result)
        with lock:
            jobs[job].update(status="complete",progress=1.,loss=result["metrics"]["final_loss"])
    except Exception as exc:
        with lock:
            jobs[job].update(status="error",error=str(exc))


@app.post("/train-surrogate",status_code=202)
def train_surrogate(req:SurrogateRequest):
    try:
        p=parameters(req.model,req.params)
    except ValueError as exc:
        raise HTTPException(422,str(exc)) from exc
    with lock:
        if any(j["status"] in ("queued","training") for j in jobs.values()):
            raise HTTPException(409,"A training experiment is already running")
        job=uuid.uuid4().hex
        jobs[job]={"status":"queued","progress":0.,"loss":0.,"id":job}
    pool.submit(work_surrogate,job,req,p)
    return {"id":job}


@serialized
def work_sweep(job,req):
    try:
        all_params=list(scenarios(req.model,req.count,req.seed))
        rows=[]
        path=checkpoint(req.model)
        for i,p in enumerate(all_params):
            result=evaluate(req.model,p,path,frames=121)
            m=result["metrics"]
            rows.append({"index":i,"critical":i<2**len(p),**p,"relative_l2_percent":100*m["relative_l2"],"inference_ms":1000*m["inference_seconds"]})
            with lock:
                jobs[job].update(status="training",progress=(i+1)/len(all_params),loss=m["relative_l2"])
        folder=DATA/"sweeps"
        folder.mkdir(exist_ok=True)
        file=folder/f"{job}.csv"
        with file.open("w",newline="") as f:
            writer=csv.DictWriter(f,fieldnames=list(rows[0]))
            writer.writeheader()
            writer.writerows(rows)
        errors=sorted(r["relative_l2_percent"] for r in rows)
        summary={"model":req.model,"count":len(rows),"median_percent":errors[len(errors)//2],"max_percent":errors[-1],"critical_max":max(r["relative_l2_percent"] for r in rows if r["critical"]),"csv":str(file),"worst":sorted(rows,key=lambda r:r["relative_l2_percent"],reverse=True)[:5]}
        with lock:
            jobs[job].update(status="complete",progress=1.,summary=summary)
    except Exception as exc:
        with lock:
            jobs[job].update(status="error",error=str(exc))


@app.post("/sweep",status_code=202)
def sweep(req:SweepRequest):
    if req.model not in SPECS:
        raise HTTPException(422,"Unknown model")
    with lock:
        if any(j["status"] in ("queued","training") for j in jobs.values()):
            raise HTTPException(409,"A training experiment is already running")
        job=uuid.uuid4().hex
        jobs[job]={"status":"queued","progress":0.,"loss":0.,"id":job,"kind":"sweep"}
    pool.submit(work_sweep,job,req)
    return {"id":job}


@app.get("/jobs/{job}")
def job_status(job:str):
    with lock:
        item=jobs.get(job)
        if item is None:
            raise HTTPException(404,"Job not found")
        return dict(item)


@app.get("/experiments")
def history():
    with Session(engine) as db:
        rows=db.scalars(select(Experiment).order_by(Experiment.created.desc()).limit(100)).all()
        return [{"id":r.id,"model":r.model,"created":r.created,"metrics":json.loads(r.result)["metrics"]} for r in rows]


@app.get("/experiments/{id}")
def result(id:str):
    with Session(engine) as db:
        row=db.get(Experiment,id)
        if row is None:
            raise HTTPException(404,"Experiment not found")
        return Response(row.result,media_type="application/json")


@app.get("/demo/{model}")
def demo(model:str):
    if model not in SPECS:
        raise HTTPException(404,"Unknown model")
    file=ROOT/"demo"/f"{model}_surrogate.json"
    if not file.is_file():
        file=ROOT/"demo"/f"{model}.json"
    if not file.is_file():
        raise HTTPException(404,"Demo must be trained first")
    return Response(file.read_text(),media_type="application/json")


from empirical.server import app as empirical_app
app.mount("/empirical", empirical_app)

from .numerical_benchmark import compare_numeric, plate_numeric

from .insight import _run_inverse_case, run_plate_sparse
from .custom_inverse import run_custom_series, run_custom_plate
from . import extended_inverse

class InsightSeriesRequest(BaseModel):
    model: str
    params: dict[str,float]=Field(default_factory=dict)
    noise: float = Field(default=.01, ge=0, le=.1)
    seed: int = Field(default=2026, ge=0, le=2**31-1)
    observations: int = Field(default=24, ge=4, le=64)



class InsightPlateRequest(BaseModel):
    alpha: float = Field(default=.09,ge=.03,le=.15)
    amplitude: float = Field(default=80,ge=20,le=120)
    ambient: float = Field(default=20,ge=10,le=35)
    sensors: int = Field(default=9, ge=4, le=25)
    noise: float = Field(default=.01, ge=0, le=.1)
    seed: int = Field(default=2026, ge=0, le=2**31-1)
    resolution: int = Field(default=25, ge=17, le=41)
    frames: int = Field(default=21, ge=11, le=31)

@app.post('/insights/preview')
@serialized
def insights_preview(req: InsightSeriesRequest):
    try:
        if req.model!='plate' and req.observations<8: raise ValueError('invalid_observations')
        if req.model in extended_inverse.MODELS:
            return extended_inverse.preview(req.model,req.params,req.noise,req.seed,req.observations)
        if req.model=='plate':
            from .insight import _plate_exact, _sensor_layout, _sample_field
            import numpy as np
            q=InsightPlateRequest(**req.params,sensors=req.observations,noise=req.noise,seed=req.seed)
            side=np.linspace(0,1,q.resolution); times=np.linspace(0,1,q.frames)
            sensors=side[np.abs(side[None,None,:]-_sensor_layout(q.sensors)[:,:,None]).argmin(axis=2)]
            train=np.where(np.arange(q.frames)%3!=2)[0]; test=np.where(np.arange(q.frames)%3==2)[0]
            obs,_=_sample_field(_plate_exact(q.alpha,side,times),side,sensors,train,q.noise,np.random.default_rng(q.seed))
            return {'model':'plate','kind':'plate_preview','times':times.tolist(),'sensor_xy':sensors.tolist(),'train_times':train.tolist(),'hold_times':test.tolist(),'observed':(q.ambient+q.amplitude*obs).tolist()}
        if req.model not in ('oscillator','heat'): raise ValueError('unsupported_model')
        from .insight import _obs_from_truth
        from .research import INVERSE
        curated={'oscillator':{'damping':.62,'stiffness':5.4,'amplitude':1.4,'duration':6.2},'heat':{'diffusivity':1.7,'amplitude':72.,'ambient':18.,'duration':2.4}}
        p=parameters(req.model,{**curated[req.model],**req.params}); key,ch=INVERSE[req.model]
        t,obs,_,holdout,_=_obs_from_truth(req.model,p,ch,req.observations,req.noise,req.seed)
        return {'model':req.model,'kind':'timeseries','t':t[~holdout].tolist(),'observed':obs[~holdout].tolist(),'holdout':[False]*int((~holdout).sum()),'held_out':int(holdout.sum()),'known_params':{k:v for k,v in p.items() if k!=key},'parameter':key}
    except (ValueError,KeyError,RuntimeError) as exc:
        raise HTTPException(422,str(exc)) from exc

@app.post('/insights/timeseries')
@serialized
def insights_timeseries(req: InsightSeriesRequest):
    if req.observations<8: raise HTTPException(422,'At least eight observations required')
    if req.model not in ('oscillator','heat',*extended_inverse.MODELS):
        raise HTTPException(422,'Unsupported model')
    try:
        return scientific.legacy_verification(extended_inverse.run(req.model,req.params,req.noise,req.seed,req.observations) if req.model in extended_inverse.MODELS else _run_inverse_case(req.model, req.params, req.noise, req.seed, req.observations))
    except (ValueError, KeyError, FileNotFoundError, RuntimeError) as exc:
        raise HTTPException(422, str(exc)) from exc

@app.post('/insights/plate')
@serialized
def insights_plate(req: InsightPlateRequest):
    try:
        return scientific.legacy_verification(run_plate_sparse(req.alpha, req.amplitude, req.ambient, req.sensors, req.noise, req.seed, req.resolution, req.frames))
    except (ValueError, KeyError, FileNotFoundError, RuntimeError) as exc:
        raise HTTPException(422, str(exc)) from exc


class InsightCustomRequest(BaseModel):
    model: str
    params: dict[str,float]=Field(default_factory=dict)
    observations: list[list[float]]
    uncertainty: dict|None=None

@app.post('/insights/custom')
@serialized
def insights_custom(req: InsightCustomRequest):
    try:
        if req.model in extended_inverse.MODELS: return scientific.legacy_verification(extended_inverse.run(req.model,req.params,custom=req.observations),req.uncertainty)
        return scientific.legacy_verification(run_custom_series(req.model, req.observations, req.params) if req.model != "plate" else run_custom_plate(req.observations, req.params),req.uncertainty)
    except (ValueError, KeyError, FileNotFoundError, RuntimeError) as exc:
        raise HTTPException(422, str(exc)) from exc

from empirical.spring_model import run_spring, measurements as spring_measurements
from empirical.benchmark import split as split_observations

class SpringExperimentRequest(BaseModel):
    mode: str = "gap"
    fraction: float = Field(default=.2, ge=.05, le=.9)
    epochs: int = Field(default=1200, ge=1, le=5000)
    seed: int = Field(default=17, ge=0, le=2**31-1)
    weight: float = Field(default=1., ge=.01, le=100)

@app.post('/insights/spring/preview')
@serialized
def spring_preview(req: SpringExperimentRequest):
    try:
        t,x=spring_measurements()
        train,test=split_observations(t,req.mode,req.fraction,req.seed)
        return {'model':'spring','t':t[train].tolist(),'observed':x[train].tolist(),'available':len(train),'held_out':len(test),'window':[float(t[0]),float(t[-1])]}
    except (ValueError,RuntimeError) as exc:
        raise HTTPException(422,str(exc)) from exc

@app.post('/insights/spring')
@serialized
def spring_experiment(req: SpringExperimentRequest):
    try:
        return run_spring(req.mode, req.fraction, req.epochs, req.seed, req.weight)
    except (ValueError, RuntimeError) as exc:
        raise HTTPException(422, str(exc)) from exc

class NumericBenchmarkRequest(BaseModel):
    model: str
    params: dict[str,float]=Field(default_factory=dict)
    frames: int=Field(default=121,ge=41,le=481)
    repeats: int=Field(default=3,ge=1,le=5)
    rtol: float=Field(default=1e-6,ge=1e-9,le=1e-3)
    resolution: int=Field(default=25,ge=9,le=51)

@app.post('/numerical/benchmark')
@serialized
def numerical_benchmark(req:NumericBenchmarkRequest):
    try:
        if req.model=='plate2d':
            if set(req.params)-{'alpha','amplitude','ambient'}:raise ValueError('Unknown plate parameters')
            return plate_numeric(**req.params,resolution=req.resolution,frames=min(req.frames,81),repeats=req.repeats)
        return compare_numeric(req.model,req.params,req.frames,req.repeats,req.rtol)
    except (ValueError,RuntimeError,FileNotFoundError) as e:raise HTTPException(422,str(e)) from e

@app.get('/')
def research_home():return {'application':'PINN LAB Research','interface':'Godot','status':'ok'}

@app.get('/evidence')
def evidence():
    data=json.loads((ROOT/'all9_training_results'/'manifest.json').read_text())
    return {'original_manifest':data,'empirical_models':['pendulum'],'numerical_models':list(SPECS)+['plate2d'],'ablation':json.loads((ROOT/'research'/'surrogates'/'ablation.json').read_text())}

@app.get('/numerical/saved/{model}')
def numerical_saved(model:str):
    if model not in {*SPECS,'plate2d'}:raise HTTPException(404)
    p=ROOT/'backend'/'numeric_results'/f'{model}.json'
    if not p.is_file():raise HTTPException(404)
    return json.loads(p.read_text())

@app.get('/replication/data')
def replication_data():
    import pandas as pd
    folder=ROOT/'backend'/'empirical'
    def rows(name):
        path=folder/name
        return json.loads(pd.read_csv(path).to_json(orient='records')) if path.is_file() else []
    return {'protocol':json.loads((folder/'replication_protocol.json').read_text()),'runs':rows('replication_results.csv'),'strong_baselines':rows('strong_baseline_audit.csv')}

@app.get('/replication/download/{name}')
def replication_download(name:str):
    from fastapi.responses import FileResponse
    if name not in ('replication_results.csv','strong_baseline_audit.csv','replication_protocol.json'):raise HTTPException(404)
    p=ROOT/'backend'/'empirical'/name
    if not p.is_file():raise HTTPException(404)
    return FileResponse(p,filename=name)

from . import scientific

class ScientificRequest(BaseModel):
    model: str
    params: dict[str,float]=Field(default_factory=dict)
    observations: list[list[float]]=Field(default_factory=list,max_length=2048)
    uncertainty: dict=Field(default_factory=lambda:{'mode':'none'})
    inverse: bool=True
    seed: int=Field(default=2026,ge=0,le=2**31-1)
    holdout_fraction: float=Field(default=.25,ge=0,le=.5)
    starts: int=Field(default=3,ge=1,le=8)
    max_nfev: int=Field(default=70,ge=10,le=200)
    channel: int|None=None
    holdout: list[bool]|None=Field(default=None,max_length=2048)

@app.get('/scientific/models')
def scientific_models():
    return {m:{**scientific.schema(m),'training':scientific.training_metadata(m, checkpoint(m) if m!='plate' else None)} for m in (*SPECS,'plate')}

@app.post('/scientific/run')
@serialized
def scientific_run(req:ScientificRequest):
    try:
        return scientific.run(req.model,req.params,req.observations,req.uncertainty,req.inverse,req.seed,req.holdout_fraction,req.starts,req.max_nfev,req.channel,checkpoint(req.model) if req.model!='plate' else None,req.holdout)
    except (ValueError,RuntimeError,KeyError,FileNotFoundError,ArithmeticError) as exc:
        raise HTTPException(422,str(exc)) from exc

class ScientificExampleRequest(BaseModel):
    model: str
    params: dict[str,float]=Field(default_factory=dict)
    channel: int|None=None
    count: int=Field(default=24,ge=8,le=128)
    noise: float=Field(default=.01,ge=0,le=.2)
    seed: int=Field(default=2026,ge=0,le=2**31-1)

@app.post('/scientific/example')
@serialized
def scientific_example(req:ScientificExampleRequest):
    try:
        return scientific.example(req.model,req.params,req.channel,req.count,req.noise,req.seed)
    except (ValueError,RuntimeError,KeyError) as exc:
        raise HTTPException(422,str(exc)) from exc

from . import replay

class ReplayRequest(BaseModel):
    model: str
    trace: dict
    experiment: dict
    uncertainty: dict

@app.post('/scientific/replay')
def scientific_replay(req:ReplayRequest):
    try:
        return replay.evaluate(req.model, req.trace, req.experiment, req.uncertainty)
    except (ValueError, KeyError, TypeError, IndexError, ArithmeticError) as exc:
        raise HTTPException(422, str(exc)) from exc
