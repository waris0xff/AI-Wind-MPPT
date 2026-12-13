# AI-Based Adaptive MPPT for Wind Energy Conversion Systems

A simulation-only comparative study of sensorless artificial neural network (ANN), perturb-and-observe (P&O), and fixed-duty (0.72) control for a small wind energy conversion system.

## System architecture
Wind turbine → permanent-magnet synchronous generator (PMSG) → three-phase diode rectifier → DC link → averaged-switch boost converter → resistive load.

## Software
MATLAB R2026b, Simulink, Simscape, Simscape Electrical and Deep Learning Toolbox.

## Reported simulation results
Load energy after 10 seconds, from the submitted Results.csv:

| Wind profile | Fixed duty (J) | P&O (J) | ANN (J) |
|---|---:|---:|---:|
| Wind steps | 3956.96 | 3829.98 | 3993.58 |
| Wind gusts | 3798.54 | 3674.38 | 3835.17 |

All six submitted cases passed the implemented screening checks. The ANN gains are modest relative to the tuned fixed-duty baseline; these are simulation results, not experimental hardware validation.

## Reproduction
After the source files are uploaded, open `MATLAB simulation files` as the MATLAB Current Folder and run:

```matlab
bdclose('all')
run_project
```

Run `run_validation` for Cp curve and settling-time analysis, or `view_model` to inspect the arranged ANN model. The saved ANN is used by the main runner; optional training is not required.

## Repository status
Documentation initialized. Original simulation files, models, datasets, figures, report and presentation are pending upload. The intended directory layout retains the original simulation folder structure to preserve relative paths.
