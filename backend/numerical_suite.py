import json,csv
from pathlib import Path
from lab.physics import SPECS
from lab.numerical_benchmark import compare_numeric,plate_numeric
root=Path(__file__).resolve().parent/'numeric_results';root.mkdir(exist_ok=True)
rows=[]
for m in [*SPECS,'plate2d']:
    d=plate_numeric(repeats=3) if m=='plate2d' else compare_numeric(m,{},repeats=3)

    (root/(m+'.json')).write_text(json.dumps(d,indent=2,allow_nan=False))
    for r in d['methods']:rows.append({'model':m,'method':r['method'],'l2_percent':r.get('l2_percent'),'scaled_rmse':r.get('scaled_rmse'),'median_ms':r.get('median_ms'),'status':r['status']})
    print(m,flush=True)
with (root/'summary.csv').open('w',newline='') as f:
    w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
