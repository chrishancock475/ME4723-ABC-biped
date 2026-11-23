# PID balance controller (simulation only, not yet in the firmware)

A fixed-gain PID on the torso pitch, as an alternative to the gain-scheduled LQR, for the short light-leg design and the `results_short_ss24` gait. It runs with the firmware's timing:
- 200 Hz control;
- 50 Hz servo refresh;
- 0.1° servo steps;
- 10 ms IMU filter.

## Control law

```
e     = torso pitch (rad, > 0 = leaning forward), from the IMU through a 10 ms filter
de/dt = pitch rate (gyro, same filter)
I     = integral of e (anti-windup: |Ki * I| <= 10 deg)

du_hip  = Kp_h*e + Ki_h*I + Kd_h*de/dt
du_knee = Kp_k*e + Ki_k*I + Kd_k*de/dt
```

- **Which leg:** the correction goes to the **stance leg only**. This is the leg the robot rolls on in that step, the same one the LQR schedules on.
- **How it's applied:** the correction is added to the planned hip and knee angles and limited to ±25°.
- **What it doesn't use:** joint feedback and gain scheduling.

| Gain | Hip | Knee |
|---|---|---|
| Kp (rad per rad) | −0.1121 | +0.0005 |
| Ki (rad per rad·s) | −0.0036 | −0.0034 |
| Kd (rad per rad/s) | −0.1035 | +0.1883 |

These are in the simulation's joint coordinates `th`. The team convention is q = TH_CAD − th, so the signs flip in q.

**In plain terms:**
- **Torso leaning forward:** the stance thigh swings back.
- **Torso pitching forward fast:** the thigh swings back and the knee bends forward.
- **The derivative term does most of the work.** The integral is tiny: a 10× larger integral falls, so this is close to a PD controller.

## How the gains were chosen

1. **Copying the LQR doesn't work.** Using the LQR's averaged pitch and pitch-rate gains as a plain PID falls within about 1 s. The LQR also feeds back the joint errors, which reduces its effective pitch gain.
2. **Design on linear models** (`analysis/pid_design.m`). The script uses the 64 saved LQR linear models (`results_physics/lqr_gains`), plus the gait's own pitch disturbance: the affine term the LQR design drops.
   - It simulates 3 gait cycles with the firmware timing.
   - It minimises the LQR's own cost: contact position on the sole ≫ pitch > joints.
   - On that model the LQR scores 94 and this PID scores 93.
   - Higher-gain optima scored better on the linear model (62–81) but fell in the full simulation.
3. **Trimmed in the full 3D physics simulation.** Kp was reduced by 10%.
   - Kp +10%, Kd ±10%, Kp or Kd ±25%, correcting both legs on the floor, 10× the integral, and pure PD all fall in the start/stop sequence.
   - Pure PD at the original Kp does pass the nominal sequence, but it fails the robustness cases (see the next table).

## Simulation results (full start/stop sequence: stand, walk, stop, stand, walk, stop, stand)

| Case | PID (this) | LQR |
|---|---|---|
| Nominal (`pid_final`) | **Stays up**: walks 335 + 349 mm, stands still between and after | Stays up (391 + 384 mm) |
| Slower servos than designed (4.5 Hz) | **Stays up** | Stays up |
| Slippery floor (friction 0.3) | **Falls** 2.2 s into the second walk | Stays up |
| Faster servos (8 Hz) | **Falls** in the second walk (21.7 s) | Falls while walking |
| Continuous walking, 25 s (original Kp) | Stays up, 971 mm | Stays up |

Torso tilt with the PID, nominal run: fore-aft −22° to +9°, sideways ±14°. With the LQR: −21° to +11° fore-aft and ±11° sideways.

**Conclusion:** the PID walks and stops on command in simulation, about as well as the LQR in the nominal case. Its margin is narrower: it fails on the slippery floor where the LQR doesn't, and it only works in a narrow band of gains. On hardware, expect to tune Kd first.

## Files

- **Results:** `physics_startstop.png` (plot), `physics_startstop.gif` (animation), `physics_summary.txt`.
- **Simulation:** `analysis/physics_tipover_sim.m`. Options `pidOn`, `pidKp`, `pidKi`, `pidKd`, `pidLegs`, `pidIMaxDeg`; the defaults are the gains above. Batch mode `'pidtune'`.
- **Design script:** `analysis/pid_design.m`, which compares the PID against the LQR on the linear models.
- **Tuning runs:**
  - `results_physics/pid/b1_*` to `b5_*`;
  - `results_physics/pid_design_floor`, `pid_design_stance` (the design search; stopped partway);
  - `results_physics/pid_*.log`.

Re-run the nominal case from `analysis/` in MATLAB:
```matlab
physics_tipover_sim('startstop', struct('gaitDir','results_short_ss24','legScale',0.75,'kneeAtHip',true, ...
  'thighMass',0.013,'shinMass',0.0225,'battDrop',110,'ctrlMode','none','lqrOn',false,'pidOn',true, ...
  'ctrlHz',200,'pwmHz',50,'quantDeg',0.1,'tag','pid_final'))
```
