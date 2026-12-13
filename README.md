# AI-Based Adaptive MPPT for Wind Energy Conversion Systems

Simulation-based comparative study of sensorless artificial neural network (ANN), perturb-and-observe (P&O), and fixed-duty (0.72) control for a small wind energy conversion system.

## System architecture

Wind turbine → permanent-magnet synchronous generator (PMSG) → three-phase diode rectifier → DC link → averaged-switch boost converter → resistive load.

![ANN Simulink architecture](MATLAB%20simulation%20files/Figures/01_ANN_Simulink_Diagram.png)

## Reported simulation results

Load energy integrated over **10–24 s** of each 24-second simulation, as recorded in [Results.csv](MATLAB%20simulation%20files/Results/Results.csv).

| Wind profile | Fixed duty (J) | P&O (J) | ANN (J) | ANN vs P&O | ANN vs fixed |
|---|---:|---:|---:|---:|---:|
| Wind steps | 3956.96 | 3829.98 | 3993.58 | +4.27% | +0.93% |
| Wind gusts | 3798.54 | 3674.38 | 3835.17 | +4.38% | +0.96% |

All six reported simulations passed the implemented screening checks. ANN does not settle fastest for every wind change. These results are simulation evidence, not experimental hardware validation.

![Energy comparison](MATLAB%20simulation%20files/Results/01_Energy_Comparison.png)

## Repository organization

- [Documentation](Documentation): final report and presentation.
- [MATLAB simulation files](MATLAB%20simulation%20files): original simulation workspace, instructions and original file manifest.
  - Data: training scans, labels and saved ANN.
  - Figures: architecture and training evidence.
  - Models: Simulink models and optional training script.
  - Results: simulation metrics, plots and validation evidence.

The original simulation workspace structure is retained so relative paths in the MATLAB scripts remain valid. The presentation video and generated Simulink caches are intentionally excluded.

## Reproduction

Required software: MATLAB R2026b, Simulink, Simscape, Simscape Electrical and Deep Learning Toolbox.

Set the MATLAB Current Folder to `MATLAB simulation files` and run:

```matlab
bdclose('all')
run_project
```

Use `run_validation` for aerodynamic model checks and settling-time analysis and `view_model` for the arranged ANN model. The saved ANN is intended for the normal runner; optional retraining is unnecessary.

See [original detailed instructions](MATLAB%20simulation%20files/README_START_HERE.txt) for methodology, prerequisites, and limitations.

## Repository completeness

All 31 project files are present, including five MATLAB scripts, five Simulink models, the trained ANN, training datasets, simulation results, validation evidence, report and presentation. The original file manifest predates the final supplemental validation. Repository paths and file hashes have been checked against the prepared project archive; the simulations have not been independently rerun during repository verification.
