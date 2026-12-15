import csv
from pathlib import Path
import sys

import numpy as np

root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/"backend"))
from lab.contacts import evaluate_contacts, clearance
from lab.parametric import scenarios
from lab.physics import SPECS

rows=[]
for i,p in enumerate([SPECS["projectile"].defaults,*scenarios("projectile",32,2026)]):
    r=evaluate_contacts(p)
    clear=min(clearance(q[:2]) for key in ("pinn","reference") for q in r[key])
    rows.append({"case":i,**p,"min_clearance_m":clear,"pinn_impacts":len(r["contacts"]["pinn"]),"reference_impacts":len(r["contacts"]["reference"]),"same_sequence":r["contacts"]["same_sequence"],"position_rmse_m":r["metrics"]["position_rmse_m"],"contact_time_max_error_s":r["metrics"]["contact_time_max_error_s"]})
with (root/"research/contact_validation.csv").open("w",newline="") as f:
    w=csv.DictWriter(f,fieldnames=list(rows[0])); w.writeheader(); w.writerows(rows)
print("cases",len(rows),"min clearance",min(r["min_clearance_m"] for r in rows),"matching sequence",sum(r["same_sequence"] for r in rows),"position median/max",np.median([r["position_rmse_m"] for r in rows]),max(r["position_rmse_m"] for r in rows))
