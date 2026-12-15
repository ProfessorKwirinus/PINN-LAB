import argparse
import json
from pathlib import Path
import numpy as np
import torch
from lab.training import Network, tensor


def verify(checkpoint, result):
    c=torch.load(checkpoint,map_location="cpu",weights_only=True)
    assert c["model"]==result["model"]
    assert c["params"]==result["params"]
    assert c["epochs"]==result["epochs"]
    assert c["seed"]==result["seed"]
    t=np.array(result["t"])
    expected=np.array(result["pinn"])
    actual=np.zeros_like(expected)
    with torch.no_grad():
        if c["model"]=="heat":
            net=Network(2,1,40)
            net.load_state_dict(c["weights"][0]["state_dict"])
            z=tensor(np.stack(np.meshgrid(result["x"],t/c["params"]["duration"],indexing="xy"),-1).reshape(-1,2))
            u=torch.sin(torch.pi*z[:,0:1])*(1+z[:,1:2]*net(z))
            actual=c["params"]["ambient"]+c["params"]["amplitude"]*u.numpy().reshape(expected.shape)
        else:
            for i,w in enumerate(c["weights"]):
                a,b=w["interval"]
                select=(t>=a)&((t<b) if i<len(c["weights"])-1 else (t<=b+1e-10))
                net=Network(1,len(w["start"]))
                net.load_state_dict(w["state_dict"])
                z=tensor((t[select,None]-a)/(b-a))
                if c["model"]=="wave":
                    coeff=(w["start"]+z*net(z))[:,0].numpy()
                    actual[select]=c["params"]["amplitude"]*coeff[:,None]*np.sin(np.pi*np.array(result["x"])[None,:])
                else:
                    actual[select]=(w["start"]+z*w["scale"]*net(z)).numpy()
    np.testing.assert_allclose(actual,expected,rtol=1e-8,atol=1e-8)
    return float(np.max(np.abs(actual-expected)))


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--folder",type=Path,default=Path(__file__).resolve().parents[1]/"demo")
    args=parser.parse_args()
    for file in sorted(args.folder.glob("*.pt")):
        result=json.loads(file.with_suffix(".json").read_text())
        print(file.stem, "max reconstruction error:",verify(file,result))
