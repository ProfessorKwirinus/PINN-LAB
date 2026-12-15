import argparse
import csv
import json
from pathlib import Path

import torch

from lab.parametric import CONFIG, ROOT, fit, validate, evaluate, WEIGHTS
from lab.physics import SPECS


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--models",nargs="+",choices=list(CONFIG),default=list(CONFIG))
    parser.add_argument("--steps",type=int,default=650)
    parser.add_argument("--batch",type=int,default=2048)
    parser.add_argument("--seed",type=int,default=42)
    parser.add_argument("--holdout",type=int,default=32)
    parser.add_argument("--device",choices=["cpu","cuda"],default="cpu")
    parser.add_argument("--threads",type=int,default=2)
    parser.add_argument("--validate-only",action="store_true")
    a=parser.parse_args()
    if min(a.steps,a.batch,a.holdout,a.threads)<1:
        parser.error("Steps, batch, holdout and threads must be positive")
    torch.set_num_threads(a.threads)
    output=ROOT/"research"/"surrogates"
    output.mkdir(parents=True,exist_ok=True)
    manifest={}
    if (output/"manifest.json").exists():
        manifest=json.loads((output/"manifest.json").read_text())
    for model in a.models:
        print(f"MODEL {model}",flush=True)
        if not a.validate_only:
            fit(model,a.steps,a.batch,a.seed,a.device,callback=lambda step,total,loss: print(f"{model} {step}/{total} {loss:.5g}",flush=True) if step%100==1 or step==total else None)
        sample=evaluate(model,SPECS[model].defaults)
        for folder in [ROOT/"frontend"/"demo",ROOT/"demo"]:
            folder.mkdir(exist_ok=True)
            (folder/f"{model}_surrogate.json").write_text(json.dumps(sample,allow_nan=False))
        cases=validate(model,a.holdout,a.seed+1984)
        with (output/f"{model}_holdout.csv").open("w",newline="") as f:
            writer=csv.DictWriter(f,fieldnames=list(cases[0]))
            writer.writeheader()
            writer.writerows({**row,"params":json.dumps(row["params"])} for row in cases)
        errs=sorted(row["relative_l2_percent"] for row in cases)
        manifest[model]={"training_points":sample["training"]["training_points"],"seed":sample["seed"],"training_seconds":sample["training"]["seconds"],"default_l2_percent":100*sample["metrics"]["relative_l2"],"holdout_count":len(cases),"median_l2_percent":errs[len(errs)//2],"max_l2_percent":max(errs),"critical_max_percent":max(r["relative_l2_percent"] for r in cases if r["critical"]),"inference_ms":1000*sample["metrics"]["inference_seconds"]}
        (output/"manifest.json").write_text(json.dumps(manifest,indent=2))
        (ROOT/"frontend"/"demo"/"manifest.json").write_text(json.dumps(manifest,indent=2))
        print(json.dumps(manifest[model]),flush=True)


if __name__=="__main__":
    main()
