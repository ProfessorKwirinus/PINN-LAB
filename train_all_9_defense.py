#!/usr/bin/env python3
"""Train all nine v6 PINNs safely, without overwriting shipped Godot weights.

Run from this file placed at the root of PINN_LAB_Research_v6.
Each model fits physical collocation points. This does NOT train on laboratory data.
For a separate sensor-data PINN use the William & Mary package.
"""
from __future__ import annotations
import argparse
import csv
import json
import math
import platform
import sys
import time
import traceback
from datetime import datetime, timezone
from pathlib import Path

HERE = Path(__file__).resolve().parent
BACKEND = HERE / 'backend'
if not (BACKEND / 'lab' / 'parametric.py').is_file():
    sys.exit('ERROR: Put train_all_9_defense.py into the root of PINN_LAB_Research_v6, beside start.command.')
sys.path.insert(0, str(BACKEND))

import torch
from lab import plate
from lab.parametric import CONFIG, fit, evaluate, validate
from lab.physics import SPECS

MODELS = [*CONFIG.keys(), 'plate2d']
MODES = {
    'smoke': (2, 16, 2, 16, 1),
    'practice': (180, 256, 200, 128, 4),
    'research': (1500, 2048, 2200, 768, 128),
}


def finite(x):
    return float(x) if math.isfinite(float(x)) else None


def atomic_json(path, data):
    temporary = path.with_suffix(path.suffix + '.tmp')
    temporary.write_text(json.dumps(data, ensure_ascii=False, indent=2, allow_nan=False), encoding='utf-8')
    temporary.replace(path)


def main():
    p = argparse.ArgumentParser(description='Safe separate training and independent validation for all nine v6 physics PINNs')
    p.add_argument('--mode', choices=MODES, default='practice')
    p.add_argument('--models', nargs='+', choices=MODELS, default=MODELS)
    p.add_argument('--seed', type=int, default=20261211)
    p.add_argument('--output', type=Path, default=HERE / 'all9_training_results')
    p.add_argument('--threads', type=int, default=2)
    args=p.parse_args()
    if args.threads < 1: p.error('--threads must be positive')
    torch.set_num_threads(args.threads)
    steps, batch, plate_steps, plate_batch, holdout = MODES[args.mode]
    out = args.output.expanduser().resolve()
    out.mkdir(parents=True, exist_ok=True)
    (out / 'weights').mkdir(exist_ok=True)
    manifest = {
        'created_utc': datetime.now(timezone.utc).isoformat(),
        'project': 'PINN_LAB_Research_v6',
        'mode': args.mode,
        'seed': args.seed,
        'pytorch_version': torch.__version__,
        'python': platform.python_version(),
        'training_data_kind': 'physics residual collocation points (NOT experimentally measured sensor samples)',
        'models': {}
    }
    atomic_json(out / 'manifest.json', manifest)

    for index, name in enumerate(args.models, 1):
        print(f'\n[{index}/{len(args.models)}] TRAIN: {name}', flush=True)
        start=time.perf_counter()
        weight_path=out / 'weights' / f'{name}.pt'
        try:
            if name != 'plate2d':

                meta=fit(name, steps=steps, batch_size=batch, seed=args.seed+index,
                         device='cpu', target=weight_path)
                sample=evaluate(name, SPECS[name].defaults, path=weight_path, frames=121)
                runs=validate(name, count=holdout, seed=args.seed+6000, path=weight_path)
                cases_path=out / f'{name}_validation.csv'
                with cases_path.open('w', newline='', encoding='utf-8') as f:
                    writer=csv.DictWriter(f,fieldnames=['case','critical','params','relative_l2_percent','inference_seconds','reference_seconds'])
                    writer.writeheader()
                    for row in runs:
                        writer.writerow({**row, 'params': json.dumps(row['params'],ensure_ascii=False)})
                percentages=[finite(r['relative_l2_percent']) for r in runs]
                if any(v is None for v in percentages): raise ValueError('Nonfinite validation error')
                result={
                    'status':'ok','weights':str(weight_path.relative_to(out)),
                    'kind':'hybrid parametric physics-informed state evolution',
                    'train_steps':steps,'batch':batch,'physics_collocation_evaluations':steps*batch,
                    'heldout_scenarios':len(runs),
                    'median_relative_l2_percent':float(sorted(percentages)[len(percentages)//2]),
                    'max_relative_l2_percent':float(max(percentages)),
                    'default_relative_l2_percent':finite(100*sample['metrics']['relative_l2']),
                    'physics_residual_mse_validation':finite(meta['local_residual_mse']),
                    'train_seconds':finite(meta['seconds']),
                    'validation_csv':cases_path.name,
                }
            else:

                previous=plate.PATH
                plate.PATH=weight_path
                try:
                    meta=plate.train(steps=plate_steps,batch=plate_batch,seed=args.seed+index)
                    vals=[]
                    for alpha in [.03,.05,.09,.12,.15]:
                        r=plate.evaluate_plate(alpha=alpha,amplitude=80.,ambient=20.,frames=21,resolution=17)
                        vals.append({'alpha':alpha,'relative_l2_percent':100*r['relative_l2'],
                                     'rmse_celsius':r['rmse_c'], 'inference_ms':r['inference_ms']})
                finally:
                    plate.PATH=previous
                with (out/'plate2d_validation.csv').open('w',newline='',encoding='utf-8') as f:
                    writer=csv.DictWriter(f,fieldnames=list(vals[0]));writer.writeheader();writer.writerows(vals)
                percentages=[finite(r['relative_l2_percent']) for r in vals]
                result={
                    'status':'ok','weights':str(weight_path.relative_to(out)),
                    'kind':'direct 2D thermal PDE PINN',
                    'train_steps':plate_steps,'batch':plate_batch,
                    'physics_collocation_evaluations':plate_steps*plate_batch,
                    'heldout_parameter_values':5,
                    'median_relative_l2_percent':float(sorted(percentages)[len(percentages)//2]),
                    'max_relative_l2_percent':float(max(percentages)),
                    'physics_residual_mse_validation':finite(meta['residual_mse']),
                    'train_seconds':finite(meta['seconds']),
                    'validation_csv':'plate2d_validation.csv',
                }
            result['elapsed_total_seconds']=round(time.perf_counter()-start,3)
            print('SUCCESS',name, 'points=',result['physics_collocation_evaluations'],
                  'max_L2_%=',f"{result['max_relative_l2_percent']:.3f}",flush=True)
        except Exception as exc:
            result={'status':'error','message':str(exc),'traceback':traceback.format_exc()}
            print('FAILED',name,repr(exc),flush=True)
        manifest['models'][name]=result
        atomic_json(out/'manifest.json',manifest)

    with (out/'summary.csv').open('w',newline='',encoding='utf-8') as f:
        fields=['model','status','train_steps','batch','physics_collocation_evaluations','max_relative_l2_percent','median_relative_l2_percent','weights']
        writer=csv.DictWriter(f,fieldnames=fields);writer.writeheader()
        for name,r in manifest['models'].items(): writer.writerow({k:(name if k=='model' else r.get(k,'')) for k in fields})
    errors=[n for n,r in manifest['models'].items() if r['status']!='ok']
    print('\nFINISHED. Files:',out,'\nModels finished:',len(manifest['models'])-len(errors),'/',len(args.models),flush=True)
    print('IMPORTANT: Training used physics residuals, not nine real measurement datasets.',flush=True)
    if errors: sys.exit(1)


if __name__=='__main__':
    main()
