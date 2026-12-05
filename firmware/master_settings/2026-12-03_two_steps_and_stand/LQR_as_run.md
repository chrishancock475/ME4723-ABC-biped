# The LQR as it ran in the two-step runs of 2026-12-03 (18:54 to 19:32)

Written 2026-12-03 from the installed gain table, the design code and the run settings. "Working" here means the
two-step run (step, mirrored pose, mirrored step, standing) that completed in 4 of 8 tries; see `README.md` beside
this file and `docs/claude_notes/abc-biped-cad-state.md`.

## Model the gains were designed on

- **Type:** planar (fore-aft only) model of the robot rolling on its stance sole, linearised numerically about the
  gait plan at 64 points of the gait cycle. One gain matrix per point (gain-scheduled).
- **Robot in the model:** 100 mm legs (legScale 1.00), sole radius 200 mm, total mass 472.0 g, knee servos on the
  thighs, battery 70 mm below the hip.
- **Servos:** each a second-order position loop, 6.0 Hz natural frequency (37.7 rad/s), damping 0.8.
- **Gait it is scheduled on:** Bd48 (firmware table set 18): 48 mm step, 3.48 s per step, 6.96 s cycle.
- **Not in the model:** anything sideways, the foot tab's position, joint play. The table was generated on
  2026-12-02 22:21, before the offset shins (105-L / 111-B) were fitted.

## State, input and weights

- **State (10):** chassis pitch, pitch rate, 4 joint angles, 4 joint rates, each as a deviation from the plan.
  Joint order: left hip, left knee, right hip, right knee.
- **Input (4):** a correction added to each servo's planned angle.
- **Cost on the state** (each term is 1 / scale squared):

| Term | Scale |
|---|---|
| Stance-foot contact position on the sole | 30 mm |
| Chassis pitch | 10 deg |
| Pitch rate | 60 deg/s |
| Each joint angle | 20 deg |
| Each joint rate | 200 deg/s |

- **Cost on the input:** 6 deg per stance-leg servo (`lqrInDeg` 6); swing-leg servos cost 10 times more.
- **Solver:** MATLAB `lqr` (continuous time) at each of the 64 points.

## What the gains look like

The stance leg does nearly all the work; swing-leg gains are about 100 times smaller. At the standing phase
(left leg in front), in rad of correction per rad of pitch and per rad/s of pitch rate:

| Joint | Pitch | Pitch rate |
|---|---|---|
| Stance hip | -0.413 | +0.045 |
| Stance knee | -0.164 | -0.172 |
| Swing hip | -0.001 | -0.007 |
| Swing knee | -0.001 | -0.002 |

The matrix norm varies only from 0.69 to 0.73 over the cycle. The firmware applies `correction = -K x`.

## How the firmware ran it

- **Loop:** 200 Hz. The joint states come from a servo observer (the same 6 Hz model), not from a measurement.
- **Whole-table multiplier:** 0.75 (`k_scale`): the robot ran at three quarters of the designed gain.
- **Knee multiplier on one leg:** 1.0 (`k_knee`): no extra cut.
- **Correction limit:** 25 deg per joint. The falls reached it; the completed runs stayed far below.
- **Fade-in at unlock:** 0.15 s (`fade`).
- **Pitch reference:** the chassis rotation is subtracted from the measured pitch at full share (`phi_ref` 1), with
  the rotation itself at half (step 1, `phi_scale` 0.5) or a quarter (step 2, 0.25).
- **Pitch estimate:** complementary filter with a 5 s accelerometer time constant (`acc_tau` 5; firmware default 1 s).
- **Pitch-rate filter:** 8 Hz low-pass plus a notch, moved from 28 Hz to 5.45 Hz (sharpness 2) for the steps.
- **Extra loops:** the tilt loop (`tb_kp`), contact-centring loop (`cc_t`), chassis-tilt balancer (`ct_t`) and
  rocking damper (`ld_k`) were all off: their defaults are zero and the runs did not set them.
- **Backup gain table:** not in this build (`USE_LQR_BACKUP` 0).

## Things to be careful about

- The project guide (`CLAUDE.md`, "Current state") still says "input weight 3.75, plus a backup 4.0 table". That
  is out of date: the robot runs input weight 6 with no backup table.
- The standing lean, knee trim and contact corrections in those runs were done by the PC script around the LQR,
  not by the LQR.
- On one leg the balance did not hold a leaned-back pitch reference in the 19:32 run, so these gains are not shown
  to be adequate for step 2.

## Sources

- `firmware/biped_walker/gait_tables_walk_Bd48.h`: header lines and `LQR_K[64][4][10]`.
- `analysis/physics_tipover_sim.m`: function `lqrTable` (weights, linearisation).
- `firmware/biped_walker/Gait.h`: `step` (how the gains are applied) and `observe` (servo observer).
- `firmware/biped_walker/config.h` and `biped_walker.ino`: loop rate, filters, parameter table.
- `README.md` in this folder: the run command with its settings.
