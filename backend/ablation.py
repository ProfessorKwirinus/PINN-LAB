import csv
import json

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import torch

from lab.parametric import CONFIG, Flow, ROOT, evaluate, scenarios


class ZeroCorrection(Flow):
    def correction(self,y,p,h):
        return torch.zeros_like(y)


def main():
    torch.set_num_threads(1)
    folder=ROOT/"research"/"surrogates"
    rows=[]
    summary={}
    for m in CONFIG:
        net=ZeroCorrection(m).eval()
        case_rows=[]
        for i,p in enumerate(scenarios(m,16,seed=3301)):
            trained=evaluate(m,p,frames=121)["metrics"]["relative_l2"]*100
            baseline=evaluate(m,p,frames=121,net_override=net)["metrics"]["relative_l2"]*100
            item={"model":m,"case":i,"params":json.dumps(p),"hybrid_pinn_l2_percent":trained,"taylor_without_nn_l2_percent":baseline}
            case_rows.append(item)
        rows.extend(case_rows)
        a=np.array([r["hybrid_pinn_l2_percent"] for r in case_rows])
        b=np.array([r["taylor_without_nn_l2_percent"] for r in case_rows])
        summary[m]={"scenarios":len(a),"hybrid_median":float(np.median(a)),"taylor_median":float(np.median(b)),"improved_cases":int((a<b).sum()),"hybrid_maximum":float(a.max()),"taylor_maximum":float(b.max())}
        print(m,summary[m],flush=True)
    with (folder/"ablation.csv").open("w",newline="") as f:
        writer=csv.DictWriter(f,fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    (folder/"ablation.json").write_text(json.dumps(summary,indent=2))
    fig,ax=plt.subplots(figsize=(12,5))
    x=np.arange(len(summary))
    ax.bar(x-.18,[s["taylor_median"] for s in summary.values()],.36,label="Taylor prior without neural correction",color="#ffb45c")
    ax.bar(x+.18,[s["hybrid_median"] for s in summary.values()],.36,label="Trained hybrid PINN",color="#33ddc6")
    ax.set_yscale("log")
    ax.set_xticks(x,list(summary))
    ax.set_ylabel("Median scaled relative L2 (%)")
    ax.set_title("Ablation study: isolated contribution of the neural correction")
    ax.grid(axis="y",alpha=.25)
    ax.legend()
    fig.tight_layout()
    fig.savefig(folder/"ablation.png",dpi=150)


if __name__=="__main__":
    main()
