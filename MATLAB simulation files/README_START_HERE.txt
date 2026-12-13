GROUP 18 | AI-BASED ADAPTIVE MAXIMUM POWER POINT TRACKING
Small Wind Energy Conversion System | MATLAB R2026b
Faculty of Engineering and Technology, Jamia Millia Islamia
Electrical Engineering | AI for Power Electronics (EEO-701)
Faculty Guide: Dr. Azra Malik
Team: Waris Khan (23BEE061), Tausif Raza (23BEE059), Saheb Anees (23BEE056)

PROJECT OVERVIEW
================
Simulation-only comparison of sensorless artificial neural network (ANN),
perturb-and-observe (P&O), and fixed-duty control in a small wind energy
conversion system. The physical model includes a wind turbine, permanent-
magnet synchronous generator (PMSG), three-phase diode rectifier, DC link,
and averaged-switch boost converter feeding a resistive load.

SOFTWARE REQUIREMENTS
=====================
MATLAB R2026b, Simulink, Simscape, Simscape Electrical, and Deep Learning Toolbox.
Extract the entire submission folder before running. An installed MATLAB
license and the listed toolboxes are required; no hardware is required.

QUICK START — REPRODUCE FINAL PERFORMANCE
========================================
1. Open MATLAB R2026b.
2. Set MATLAB's Current Folder to the extracted Group18_AI_MPPT_Submission
   folder (the folder containing run_project.m).
3. Run in the Command Window:

       bdclose('all')
       run_project

4. Wait for the six simulations (three controllers x two wind profiles).
5. Confirm the message: STANDALONE PROJECT RUN PASSED.
6. See Results/Results.csv, Results/Run_Log.txt and Results/01..03 PNGs.

SUPPLEMENTAL VALIDATION — Cp CURVE AND TRACKING SPEED
====================================================
After the main project has been verified, run:

       bdclose('all')
       run_validation

This command independently reruns the six simulation cases using a temporary
copy of the runner, evaluates the implemented Cp curve, and measures 5%-band
load-power settling times after wind steps. It writes the following files to
Results/ and removes the temporary trace CSVs after successful completion:

  04_Cp_Curve_Validation.png  -- Cp versus tip-speed-ratio plot
  05_Tracking_Speed.png       -- Controller settling-time chart
  Tracking_Speed.csv          -- Four wind steps x three controllers
  Cp_Curve_Data.csv           -- Numerical Cp curve values
  Cp_Validation.txt           -- Cp model checks and qualification
  Tracking_Method.txt         -- Tracking-speed metric and interpretation

The two validation scripts must be present in THIS root folder:
  run_validation.m
  complete_missing_validation.m

The original run_project.m, Simulink models, and trained ANN are not modified
by run_validation. Re-running validation also regenerates standard Results
outputs. The validation requires the same MATLAB products as the main runner.

VISUAL MODEL
============
To open the manually arranged ANN block diagram for review:

       view_model

This opens Models/WECS_S16_ANN_PRESENTATION.slx. It is a presentation copy,
not the independently calibrated runner; use run_project for the reported
numerical results.

FOLDER MAP
==========
ROOT/
  run_project.m                    Main reproducible simulation runner
  run_validation.m                 Supplemental self-contained validation runner
  complete_missing_validation.m    Cp verification and tracking analysis
  view_model.m                     Open the arranged Simulink diagram
  README_START_HERE.txt            This document
  FILE_MANIFEST.txt                Original package inventory (may predate validation)

Models/
  WECS_S16_ANN.slx                 ANN controller and physical system
  WECS_S16_PO.slx                  P&O controller and physical system
  WECS_S16_Fixed072.slx            Fixed-duty comparison and physical system
  WECS_S16_ANN_PRESENTATION.slx     Arranged ANN diagram for inspection
  WECS_S7_Dynamic_Wind_PMSG.slx     Physical turbine/PMSG base model
  train_ai_optional.m              Development/training reference; NOT needed to run

Data/
  Trained_ANN.mat                  Saved trained ANN and normalization information
  Training_Scan.csv                Physical power/duty scan and current audit
  MPP_Training_Labels.csv          Locally sampled training-optimum labels

Figures/
  01_ANN_Simulink_Diagram.png      Actual arranged model screenshot
  02_Heldout_Wind_Comparison.png   Held-out constant-wind comparison
  03_Power_Duty_MPP_Curve.png       Sampled electrical power versus duty evidence

Results/
  Results.csv                      Controller metrics from six simulations
  Run_Log.txt                      Reproducible simulation summary
  01_Energy_Comparison.png         Energy captured between 10 and 24 seconds
  02_Wind_Steps_Response.png       Dynamic wind-step plots
  03_Wind_Gusts_Response.png       Dynamic wind-gust plots
  04_Cp_Curve_Validation.png       Analytic Cp model-consistency check
  05_Tracking_Speed.png            Wind-step power settling comparison
  Tracking_Speed.csv               Measured response times and assessment
  Cp_Curve_Data.csv                Data behind the Cp curve
  Cp_Validation.txt                Cp validation scope
  Tracking_Method.txt              Settling-time definition and limitations

KEY REPRODUCED RESULTS
======================
Energy is integrated over t = 10..24 s, not over the full 24 s simulation.

  Wind steps: ANN 3993.58 J; P&O 3829.98 J; fixed duty 3956.96 J.
              ANN vs P&O +4.27%; ANN vs fixed +0.93%.
  Wind gusts: ANN 3835.17 J; P&O 3674.38 J; fixed duty 3798.54 J.
              ANN vs P&O +4.38%; ANN vs fixed +0.96%.

  Implemented Cp curve: peak Cp = 0.430 at tip-speed ratio 7.0.
  Wind-step power settling times (seconds):
      Step time       10      14      18      21
      ANN            1.29    3.04    2.14    0.33
      P&O            N/A     2.99    2.28    1.01
      Fixed duty     2.52    2.96    2.19    0.21

For P&O after the 10 s change, the selected late-segment reference was
unsteady; the script reports UNSTEADY_REFERENCE instead of a settling time.
ANN does not settle fastest for every change.

TECHNICAL SCOPE AND LIMITATIONS
===============================
- The implementation is a numerical Simscape/Simulink study, not a hardware
  experiment or experimental efficiency measurement.
- The generator uses a hypothetical calibrated magnetic flux of 0.075 Wb
  (six pole pairs) in the simulations. Saved model masks may show an earlier
  nominal 0.03 Wb value; run_project and run_validation apply the required
  per-simulation override without modifying saved SLX models.
- The boost-converter representation is averaged-switch; switching ripple
  and transient hardware effects have not been validated.
- ANN and P&O use duty 0.68 during the initial 10 s; fixed duty uses 0.72.
- The ANN is sensorless with respect to wind speed. Training labels are based
  on sampled local electrical power optima, not a proved global MPPT point.
- The Cp plot verifies the stated analytic aerodynamic curve's internal
  consistency (including its intended maximum), not independent experimental
  turbine Cp validation.
- Tracking times measure a 5% settling band around each controller's own
  late-interval load-power reference. They are NOT independently measured
  times to the true maximum-power point.
- Simulation current screening is not a component-rating certification.
- Mechanical/electrical energy and rotor kinetic energy accounting do not
  close a complete loss balance.

NOTES FOR REVIEWERS
===================
- Do not rename the .slx models in File Explorer: internal Simulink model
  names must remain consistent.
- If a same-named model is loaded from a different folder, run bdclose('all')
  and select this submission's root as the Current Folder before running.
- MATLAB may generate slprj or .slxc cache files during execution; these are
  normal and not part of the essential project sources.
- The saved ANN is already available. Do not run train_ai_optional.m for
  normal reproduction: it is slow and may overwrite development outputs.
