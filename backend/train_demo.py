import argparse
import json
from pathlib import Path
from lab.physics import SPECS
from lab.training import run
import matplotlib
matplotlib.use("Agg")
from matplotlib import pyplot as plt
import numpy as np


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--epochs",type=int,default=120)
    parser.add_argument("--seed",type=int,default=42)
    parser.add_argument("--model",choices=["all",*SPECS],default="all")
    args=parser.parse_args()
    folder=Path(__file__).resolve().parents[1]/"demo"
    folder.mkdir(exist_ok=True)
    for model,spec in SPECS.items():
        if args.model not in ("all",model):
            continue
        result=run(model,spec.defaults,args.epochs,args.seed,lambda q,l:print(f"{model}: {q:.0%}, loss={l:.3e}",flush=True) if q==1 else None,folder/f"{model}.pt")
        (folder/f"{model}.json").write_text(json.dumps(result,allow_nan=False))
        frontend=folder.parent/"frontend"/"demo"
        frontend.mkdir(exist_ok=True)
        (frontend/f"{model}.json").write_text(json.dumps(result,allow_nan=False))
        t=np.array(result["t"])
        ref=np.array(result["reference"])
        pred=np.array(result["pinn"])
        i=32 if model in ("heat","wave") else 1 if model=="projectile" else 0
        fig,ax=plt.subplots(2,1,figsize=(8,6),layout="constrained")
        ax[0].plot(t,ref[:,i],label="Reference")
        ax[0].plot(t,pred[:,i],"--",label="PINN")
        ax[0].set(xlabel="Time (TU)" if model=="orbit" else "Time (s)",ylabel="Temperature (°C)" if model=="heat" else "Displacement (m)" if model=="wave" else spec.labels[i],title=spec.title)
        ax[0].legend()
        ax[1].semilogy(np.maximum(result["loss"],1e-15))
        ax[1].set(xlabel="Logged optimization checkpoint (segments concatenated)",ylabel="Scaled residual MSE")
        fig.savefig(folder/f"{model}_analysis.png",dpi=160)
        plt.close(fig)
        print(json.dumps(result["metrics"],indent=2),flush=True)


if __name__=="__main__":
    main()
