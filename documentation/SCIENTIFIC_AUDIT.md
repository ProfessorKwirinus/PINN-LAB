# Scientific audit / Науковий аудит PINN LAB

## What the algorithms actually do
Eight time-dependent forward systems use a pretrained physics-informed neural correction to a Taylor integrator, not nine independent laboratory-trained networks. The 2D plate has its own PDE PINN. The controlled inverse problems fit parameters of these surrogates and compare with physical solvers. The empirical pendulum and spring experiments train PINNs against visible measurements plus a physics residual. No synthetic collocation point is an empirical measurement. A holdout from a recording is not independent-record generalization.

## Recorded forward benchmark (not timings on the current computer)

| System | Neural L2, % | Best classical L2, % | Conclusion |
|---|---:|---:|---|
| Projectile | 0.005583 | 0 | Exact formula preferred |
| Oscillator | 0.029270 | 0 | Exact formula preferred |
| Pendulum | 0.021390 | 0.000191 | RK45 preferred |
| Heat rod | 0.003782 | 0 | Exact formula preferred |
| Air drag | 0.005654 | <0.000001 | RK4 preferred |
| RC circuit | 0.005339 | 0 | Exact formula preferred |
| String | 0.001445 | 0 | Exact formula preferred |
| Orbit | 0.002561 | 0.000022 | RK4 preferred |
| 2D heat plate | 0.407227 | 0 | Analytic reference preferred in this idealized case |

Source: `backend/numeric_results/*.json` (historical recorded calculations, no claim of a new hardware benchmark). Exact formula error is zero by construction when used as the reference. Neural correction improves the Taylor-only baseline in 7/8 systems; drag is the exception. Training costs are not included in the recorded inference comparisons. The forward models are negative controls, verification and an ablation, not evidence of neural superiority.

## Empirical pendulum: two physical recordings, three seeds per scenario

Source: `frontend/demo/native/replication.json` (historical experiment evidence, not displayed as a new result in the application). Number of matched trials in which PINN has lower RMSE:

| Scenario | vs calibrated ODE (fixed length) | vs calibrated ODE with effective length | vs data-only NN | vs PCHIP |
|---|---:|---:|---:|---:|
| Gap | 3/6 | 0/6 | 6/6 | 6/6 |
| Sparse | 6/6 | 6/6 | 6/6 | 1/6 |
| Tail | 0/6 | 0/6 | 6/6 | 6/6 |

Seeds are computational repetitions, not six independent physical samples. Live pendulum runs now also include the effective-length ODE and Fourier ridge baseline. No new empirical performance claims are made for these changed live protocols. A failed optimizer must not be interpreted as a successful estimate. PCHIP tail extrapolation can be unstable; comparison with it alone is not sufficient.

## Empirical spring: first 601 samples of one physical recording
20% visible observations; recorded values from `frontend/demo/inverse_lab/spring_*.json`. RMSE in mm:

| Scenario | PINN | Nonlinear calibrated ODE | Data-only NN |
|---|---:|---:|---:|
| Gap | 11.798 | 10.424 | 12.667 |
| Sparse | 4.071 | 6.060 | 4.048 |
| Tail | 18.997 | 19.877 | 30.980 |

Against calibrated nonlinear ODE, PINN is 13.2% worse in gap, 32.8% better in sparse and 4.43% better in tail. The neural network without physics slightly wins in sparse. PINN fitting took roughly 6.85–9.60 s, nonlinear ODE 2.66–4.79 s in recorded runs. These are descriptive comparisons on one recording, not a confidence interval or evidence of statistically significant generalization.

## Additional unknowns and identification limits
In addition to existing multi-parameter options for suspension and thermal systems, custom data can estimate pendulum length and initial angle, drag coefficient and initial speed, circuit resistance with supply voltage and initial charge fraction, and wave speed with amplitude. Other required physical scales remain fixed. No-observation mode is a controlled synthetic experiment, not actual identification from absent data. Bounds, normalized Jacobian sensitivity and convergence diagnostics are reported; local numerical rank cannot establish global uniqueness. The time horizon can be obtained from timestamps; it is not a fitted physical parameter. Parameters may not be separately identifiable (e.g. mass/stiffness/damping ratios or RC product). No claims of universal superiority, new laboratory training for all models, or practical cost savings are warranted.

## Scope of conclusion
PINN is potentially useful when observations are incomplete, governing equations constrain reconstruction, and physical parameters or states are unknown. Classical least squares with a good physical model may be equally good or better. Stronger baselines, multiple independent recordings, measurement uncertainty and end-to-end training cost are required for broader claims. See Grossmann et al., 2024, https://doi.org/10.1093/imamat/hxae011 and the source registry. The original agreed 25-item course bibliography was not recovered in full; reconcile it before submitting the thesis.
