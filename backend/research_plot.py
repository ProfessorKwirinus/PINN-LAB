import json
from pathlib import Path
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

from lab.parametric import ROOT


def main():
    folder=ROOT/"research"/"surrogates"
    data=json.loads((folder/"manifest.json").read_text())
    models=list(data)
    med=[data[m]["median_l2_percent"] for m in models]
    worst=[data[m]["max_l2_percent"] for m in models]
    costs=[data[m]["inference_ms"] for m in models]
    n=[data[m]["training_points"]/1e6 for m in models]
    labels=["Projectile","Oscillator","Pendulum","Heat","Drag","RC","Wave","Orbit"]
    fig,axes=plt.subplots(2,2,figsize=(13,8))
    fig.patch.set_facecolor("#08111f")
    for ax in axes.flat:
        ax.set_facecolor("#111f32")
        ax.tick_params(colors="#b6c8df")
        ax.grid(color="#29425b",alpha=.55,axis="y")
        ax.spines[:].set_color("#29425b")
        ax.set_axisbelow(True)
        ax.xaxis.label.set_color("#b6c8df")
        ax.yaxis.label.set_color("#b6c8df")
    x=np.arange(len(models))
    axes[0,0].bar(x-.19,med,.38,label="Median",color="#36ddc6")
    axes[0,0].bar(x+.19,worst,.38,label="Maximum",color="#ffb45c")
    axes[0,0].set_yscale("log")
    axes[0,0].set_ylabel("Relative L2 (%) — logarithmic")
    axes[0,0].legend(facecolor="#111f32",labelcolor="#e7f2ff")
    axes[0,0].set_title("Independent generalization",loc="left",color="white")
    axes[0,1].bar(x,n,color="#36ddc6")
    axes[0,1].set_ylabel("Million collocation points")
    axes[0,1].set_title("Training budget",loc="left",color="white")
    axes[1,0].bar(x,costs,color="#ffb45c")
    axes[1,0].set_ylabel("Milliseconds / 241 states")
    axes[1,0].set_title("CPU inference (without reference or UI)",loc="left",color="white")
    axes[1,1].bar(x,[data[m]["holdout_count"] for m in models],color="#709cff")
    axes[1,1].set_ylabel("Independent parameter combinations")
    axes[1,1].set_title("All corners + Latin Hypercube",loc="left",color="white")
    for ax in axes.flat:
        ax.set_xticks(x,labels,rotation=25,ha="right")
    fig.suptitle("PINN LAB PRO   |   PARAMETRIC RESEARCH",fontsize=20,color="#e7f2ff",ha="left",x=.07)
    fig.text(.07,.92,f"{sum(v['training_points'] for v in data.values()):,} collocation samples · {sum(v['holdout_count'] for v in data.values()):,} independent scenarios",color="#91a6bf")
    fig.tight_layout(rect=(0,.015,1,.88))
    fig.savefig(folder/"overview.png",dpi=150,facecolor=fig.get_facecolor())


if __name__=="__main__":
    main()
