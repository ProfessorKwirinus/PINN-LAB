import argparse
import csv
import json
from pathlib import Path
import matplotlib
matplotlib.use("Agg")
from matplotlib import pyplot as plt
from lab.physics import SPECS, parameters
from lab.training import run


VARIANTS={
    "projectile":{"speed":13.,"angle":63.,"gravity":9.81},
    "oscillator":{"mass":1.5,"stiffness":7.,"damping":.15,"duration":7.},
    "pendulum":{"length":1.5,"angle":80.,"duration":7.},
    "heat":{"diffusivity":1.8,"duration":2.5},
    "drag":{"mass":2.0,"drag":.10,"initial_speed":4.,"duration":3.},
    "circuit":{"resistance":1.5,"capacitance":.6,"voltage":18.},
    "wave":{"wave_speed":.6,"amplitude":.4,"duration":4.},
    "orbit":{"radius":1.8,"mu":1.2,"velocity_ratio":.88,"duration":8.},
}


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--epochs",type=int,default=120)
    parser.add_argument("--seed",type=int,default=42)
    parser.add_argument("--out",type=Path,default=Path(__file__).resolve().parents[1]/"research")
    args=parser.parse_args()
    args.out.mkdir(parents=True,exist_ok=True)
    rows=[]
    for model,spec in SPECS.items():
        for name,p,seed,epochs in [
            ("standard",{},args.seed,args.epochs),
            ("second_seed",{},args.seed+1,args.epochs),
            ("changed_physics",VARIANTS[model],args.seed,args.epochs),
        ]:
            params=parameters(model,p)
            r=run(model,params,epochs,seed,checkpoint=args.out/f"{model}_{name}.pt")
            (args.out/f"{model}_{name}.json").write_text(json.dumps(r,allow_nan=False))
            m=r["metrics"]
            rows.append({"model":model,"case":name,"seed":seed,"adam_epochs_per_segment":epochs,"relative_l2_percent":m["relative_l2"]*100,"scaled_rmse":m["scaled_rmse"],"residual_mse":m["residual_mse"],"train_s":m["train_seconds"],"reference_s":m["reference_seconds"],"params":json.dumps(params)})
            print(model,name,f"L2={m['relative_l2']*100:.5f}%",flush=True)
    with (args.out/"benchmark.csv").open("w",newline="",encoding="utf-8") as f:
        writer=csv.DictWriter(f,fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    fig,ax=plt.subplots(1,2,figsize=(11,4.5),layout="constrained")
    for i,model in enumerate(SPECS):
        group=[r for r in rows if r["model"]==model]
        for j,r in enumerate(group):
            c=["#168f83","#dc8a35","#6f88c7"][j]
            ax[0].bar(i+(j-1)*.23,r["relative_l2_percent"],.22,color=c,label=r["case"] if i==0 else None)
            ax[1].bar(i+(j-1)*.23,r["train_s"],.22,color=c,label=r["case"] if i==0 else None)
    for a in ax:
        a.set_xticks(range(len(SPECS)),list(SPECS),rotation=15)
        a.legend(fontsize=8)
        a.grid(axis="y",alpha=.2)
    ax[0].set(title="Scaled relative L2 error",ylabel="Error (%)")
    ax[1].set(title="PINN training (CPU)",ylabel="Seconds")
    fig.savefig(args.out/"benchmark.png",dpi=180)


if __name__=="__main__":
    main()
