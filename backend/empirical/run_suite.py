"""Repeated empirical experiments. Development and confirmatory recording IDs are disjoint.
Each fit sees part of its own recording; this is replicated reconstruction, NOT transfer learning.
"""
import argparse, json, time, uuid
from pathlib import Path
import numpy as np
import pandas as pd
from .benchmark import ROOT, LENGTHS, get_record, run, save


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--stage',choices=['development','confirmatory'],required=True)
    p.add_argument('--epochs',type=int,default=1000)
    p.add_argument('--seeds',nargs='+',type=int,default=[17,29,41])
    p.add_argument('--modes',nargs='+',choices=['gap','sparse','tail'],default=['gap','sparse','tail'])
    p.add_argument('--fractions',nargs='+',type=float,default=[.2])
    p.add_argument('--seconds',type=float,default=6.)
    p.add_argument('--length-ids',nargs='+',type=int,default=[1,2,3,4,5])
    p.add_argument('--condition-ids',nargs='+',type=int,default=[1,2,3])
    a=p.parse_args()
    if any(l not in range(1,6) for l in a.length_ids) or any(c not in range(1,4) for c in a.condition_ids):p.error('Invalid experiment IDs')
    if len(set(a.seeds))!=len(a.seeds):p.error('Seeds must be distinct')
    folder=ROOT/'suites'/(time.strftime('%Y%m%d-%H%M%S')+'-'+uuid.uuid4().hex[:8]);folder.mkdir(parents=True)
    attempts=[1,2] if a.stage=='development' else [3]
    protocol={**vars(a),'attempts':attempts,'primary':'held-out angular RMSE, PINN vs calibrated ODE','scope':'repeated within-record fits, not transfer','frozen_before_execution':True,'bootstrap_unit':'recording within scenario; seeds averaged first; descriptive CI'}
    (folder/'protocol.json').write_text(json.dumps(protocol,indent=2))
    records=[]
    for l in a.length_ids:
        for c in a.condition_ids:
            for r in attempts:
                df,meta=get_record(l,c,r)
                for mode in a.modes:
                    for frac in a.fractions:
                        for seed in a.seeds:
                            report,pred=run(df,meta,LENGTHS[l-1],seconds=a.seconds,mode=mode,fraction=frac,epochs=a.epochs,seed=seed)
                            out=save(report,pred); m={x['method']:x['rmse_rad'] for x in report['metrics']}
                            item={'run':out.name,'record':meta['record'],'length_id':l,'condition_id':c,'attempt':r,'sha256':meta['sha256'],'mode':mode,'fraction':frac,'seed':seed,'baseline_optimizer_success':report['baseline_optimizer_success'],**m}
                            records.append(item);pd.DataFrame(records).to_csv(folder/'runs.csv',index=False);print(item,flush=True)
    f=pd.DataFrame(records);summary=[];rng=np.random.default_rng(2026)
    for (mode,frac),part in f.groupby(['mode','fraction']):

        good=part[part.baseline_optimizer_success].copy(); good['delta']=good['Calibrated ODE']-good['PINN']; good['delta_vs_nn']=good['Data-only NN']-good['PINN'];good['delta_vs_pchip']=good['PCHIP']-good['PINN']
        per=good.groupby('record')[['delta','delta_vs_nn','delta_vs_pchip']].mean();d=per.delta.to_numpy(); n=len(d)
        boot=np.median(rng.choice(d,(2000,n),replace=True),axis=1) if n>=3 else None
        summary.append({'mode':mode,'fraction':float(frac),'records':n,'fit_runs':len(good),'baseline_failures':int(len(part)-len(good)),'median_paired_rmse_reduction_rad':float(np.median(d)) if n else None,'descriptive_bootstrap_95pct_ci':[float(x) for x in np.quantile(boot,[.025,.975])] if boot is not None else None,'share_records_pinn_beats_calibrated_ode':float(np.mean(d>0)) if n else None,'share_records_pinn_beats_data_only_nn':float(np.mean(per.delta_vs_nn>0)) if n else None,'share_records_pinn_beats_pchip':float(np.mean(per.delta_vs_pchip>0)) if n else None})
    (folder/'summary.json').write_text(json.dumps(summary,indent=2,allow_nan=False));print(folder)

if __name__=='__main__':main()
