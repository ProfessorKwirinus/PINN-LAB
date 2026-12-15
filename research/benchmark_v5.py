from pathlib import Path
import json
import sys
import csv
import numpy as np
import torch

root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/"backend"))
from lab.plate import evaluate_plate
from lab.research import inverse
from lab.physics import SPECS

torch.set_num_threads(2)
plate=[]
for alpha in np.linspace(.03,.15,21):
    r=evaluate_plate(float(alpha),80.,20.)
    plate.append({k:r[k] for k in ["alpha","relative_l2","rmse_c","max_error_c","inference_ms"]})
inverse_rows=[]
for model,spec in SPECS.items():
    for noise in [0.,.01,.05]:
        for seed in [2026,2027]:
            r=inverse(model,spec.defaults,noise=noise,seed=seed)
            inverse_rows.append({**{k:r[k] for k in ["model","parameter","true","estimated","relative_error_percent","train_rmse","holdout_rmse","evaluations","weak_identifiability"]},"noise":noise,"seed":seed})
    print(model,flush=True)
for name,rows in [("plate_validation",plate),("inverse_validation",inverse_rows)]:
    with (root/"research"/f"{name}.csv").open("w",newline="") as f:
        w=csv.DictWriter(f,fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
summary={"plate_cases":len(plate),"plate_median_l2_percent":100*float(np.median([r["relative_l2"] for r in plate])), "plate_max_l2_percent":100*max(r["relative_l2"] for r in plate),"inverse_cases":len(inverse_rows),"inverse_by_noise":[{"noise":noise,"median_error_percent":float(np.median([r["relative_error_percent"] for r in inverse_rows if r["noise"]==noise])),"max_error_percent":max(r["relative_error_percent"] for r in inverse_rows if r["noise"]==noise)} for noise in [0.,.01,.05]]}
(root/"research"/"v5_summary.json").write_text(json.dumps(summary,indent=2))
print(summary)
