"""Fixed pilot protocol repeated on a second recording, plus two extra seeds for both records."""
import json
import pandas as pd
from .benchmark import ROOT,get_sample,run,save

def main():
    settings={'seconds':6,'fraction':.2,'epochs':1000,'weight':1.,'lr':.002,'collocation':256}
    protocol={'settings':settings,'seeds':[17,29,41],'modes':['gap','sparse','tail'],'attempts':[1,3],'scope':'two recordings, within-record holdout; not independent transfer; exploratory replication, not population proof'}
    (ROOT/'replication_protocol.json').write_text(json.dumps(protocol,indent=2))
    rows=[]
    for attempt in protocol['attempts']:
        df,meta=get_sample(attempt)
        for mode in protocol['modes']:
            for seed in protocol['seeds']:

                existing=[]
                for p in (ROOT/'results').glob('*/report.json'):
                    r=json.loads(p.read_text());s=r['settings']
                    if r['dataset']['sha256']==meta['sha256'] and s['mode']==mode and s['seed']==seed and s['epochs']==1000 and s['fraction_requested']==.2 and s['start_s']==0 and s['end_s']==6 and s['physics_weight']==1 and s['lr']==.002 and s['collocation']==256:existing.append((p.parent,r))
                if existing: folder,report=existing[0]
                else:
                    report,pred=run(df,meta,.236,mode=mode,seed=seed,**settings);folder=save(report,pred)
                m={x['method']:x['rmse_rad'] for x in report['metrics']};rows.append({'record':meta['record'],'attempt':attempt,'mode':mode,'seed':seed,'run':folder.name,'baseline_success':report['baseline_optimizer_success'],**m})
                pd.DataFrame(rows).to_csv(ROOT/'replication_results.csv',index=False);print(attempt,mode,seed,round(m['PINN'],6),round(m['Calibrated ODE'],6),flush=True)
if __name__=='__main__':main()
