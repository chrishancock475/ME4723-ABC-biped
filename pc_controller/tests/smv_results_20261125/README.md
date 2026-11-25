# Suspended motion validation: 2026-11-25 session report

Spec: `docs/SPEC_suspended_motion_validation.md`. Robot hung with the chassis clamped, **right leg only** (left leg
off), Logitech C270 (camera 1) looking at the right side. Robot forward = image left. Firmware
`biped_walker 139980` (2026-11-25 13:5x build, uploaded over USB). Battery 4.1-4.2 V throughout.

Videos, serial logs and angle CSVs of every run are in `pc_controller/tests/logs_cam/` on the test PC (git-ignored).
This folder keeps the result tables, plots and the tracker settings used.

## Results (right leg)

| Test | What | Result | Key numbers | File |
|---|---|---|---|---|
| T4 | Rest hold 60 s | Steadiness **PASS**; knee rest PASS; hip absolute FAIL (camera offset, see below) | jitter p-p hip 0.08 deg, knee 0.19 deg; knee rest error +1.4 deg; hip reads +9.1 deg | `smv_t4_R_20261125_144319_*` |
| T5 | Joint direction / steps / wiring | **PASS** (with the hip measurement gain) | slopes hip +1.01, knee +1.01; worst step 1.9 / 1.2 deg; cross-talk 0.9 / 0.7 deg | `smv_t5_R_20261125_141920_*` |
| Ramp | 1 deg steps at 1 deg/s, out and back | **PASS** | slope hip 1.008, knee 1.068; linearity max 1.87 / 0.64 deg; hysteresis max 0.27 / 0.34 deg; 0 of 50 / 0 of 89 steps missed | `smv_ramp_R_20261125_143057_*` |
| T6 | E-STOP timing | **PASS** | leg starts to drop 181 ms after `x` (camera latency not removed); LIMP + LOCKED reported | `smv_t6_R_20261125_143737_*` |
| T7 / T9 | Unlock glide / rest glide | **PASS** | duration 0.98 s / 1.00 s (1.0 +-0.1); overshoot 0.1 / 0.0 deg; final error +0.1 / +0.1 deg | `smv_t7_R_20261125_143806_*` |
| T8 | Gait playback in the air, 6 cycles, 30 fps | Scored **FAIL**; motion OK by inspection | hip swing peak +46..+53 of +53 deg; knee dip -65..-90 of -85 deg; lag 0.115 s (about 0.1 s is the camera); stop to standing 1.47 s (PASS); RMS hip 6.8 / knee 5.9 deg, of which bias +5.8 / +3.8 deg | `smv_t8_R_20261125_144636_*` |

Not run: T0-T3 (manual), T10 keep-alive, T11 balance-on gait, T12 endurance, and everything on the left leg.

## What the tests found and what was changed

1. **Knee horns are fitted straight at mid-travel**, not 45 deg bent as the firmware README assumes. Found by sweeping
   each knee with `sa` and the camera (`sweep_lk_neg.jpg`, `sweep_rk_neg.jpg`). Knee zeros set to **1500 us**
   (`config.h`). Cost: the gait's deepest knee bend (-90 deg) is clipped at about -85.5 deg by the 550 / 2450 us
   pulse limits. Refitting each shin 3 spline teeth bent and going back to zeros 2000 / 1000 restores the full range.
2. **Right leg servo plugs were not where the firmware expected**: the right hip is on C1 and the right knee on C3
   (joint-by-joint camera probe). `JOINT_CONNECTOR = {4, 2, 1, 3}` in `config.h`; the left leg is *assumed* on C4 / C2 -
   check when it goes back on.
3. **Right hip zero 1361 us** (its thigh was fitted straight at that pulse) and **right knee direction reversed**
   (`SERVO_DIR = {+1, +1, -1, +1}`).
4. **IMU orientation calibrated** with the new PC-app IMU calibration window and built into `config.h`
   (`IMU_ORIENTATION_SET 1`, measured axes), because saving on the robot does not work (item 6).
5. **The right leg shook** while the battery was off (servos on USB power only): brownout, gone with the battery on.
6. **`psave` hangs the Nano** (USB and Bluetooth both stop; needs a power cycle). Not diagnosed. Until fixed, nothing
   is saved on the robot: all settings live in `config.h` and go on with a USB upload (too big for OTA).

## Measurement notes and limits (read before comparing numbers)

- **No blue torso stickers** (chassis clamped): the tracker runs in fixed-torso mode, torso = straight down in the
  image (`track_joints.py pick --no-torso`).
- **The hip axis is hidden behind the hanger.** The hip point is fitted from the arcs of the knee and shin stickers
  during T5's hip steps (`hip_pivot_fit.json`, rms 0.74 px), and the thigh angle still reads 1.5x, so a **hip
  measurement gain of 1/1.5** is applied (`hip_gain` in `smv_markers_right_leg.json`). It was checked independently: the
  shin line, which does not depend on the hip point, moved 28.9 deg for a 30 deg hip command. The absolute hip angle
  keeps a steady **+6..+10 deg offset**; hip *motion* is reliable, hip *absolute* is not. Two blue stickers on the
  chassis would remove both the gain and the offset.
- **The stickers are pale** under this lighting (green 25-30 % saturation, pink 42 %), close to the yellow servo
  leads and the red battery cable. The tracker therefore also checks positions (each sticker at the right distance
  and direction from the joint above it) and shape (round, not a wire).
- **Camera rate:** the C270 gives only 7.7 fps at 1280x720 and 30 fps at 640x480; recording now defaults to 640x480.
  T8 at 7.7 fps missed the swing peaks.
- The gain, pivot and click positions are only valid for this camera and robot position. If either moves:
  re-pick (`py -3 track_joints.py pick --camera 1 --no-torso`) and refit the pivot.

## Tool changes made during the session (pc_controller/tests)

- `track_joints.py`: fixed-torso mode, position and shape checks, hip point / hip gain from `smv_markers.json`,
  `SMV_MARKERS` override for tests, 640x480 default.
- `compare_smv.py`: glide duration from the 10-90 % crossings (min-jerk), glide overshoot / error relative to the
  pre-glide offset, and a fixed overall verdict (numpy booleans let a FAIL row through as PASS).
- `smv_run.ps1`: new `-Test ramp` (1 deg/s), `pdef` fallback after the gait when nothing is saved.
- New: `ramp_analyse.py`, `grab_frame.py`, `shake_check.py`, `joint_check.m`, `ble_console.m`, `ble_send.ps1`,
  `hips_to_zero.m`, `smv_right.ps1` (needs a terminal that allows scripts).
- `smv_selftest.py` passes after all changes.


## Left leg (afternoon, Bluetooth only)

Robot flipped so the camera sees the left leg; **the USB port can't be reached with the left leg on**, so these runs
use the new Bluetooth runner `smv_ble.py` (bleak). Robot forward = image **left** (as for the right leg). Over
Bluetooth the robot does not report joint angles, so the commanded angles are rebuilt from the commands sent and
confirmed; checked on the right-leg T5 data, this scores identically to the USB telemetry.

| Test | Result | Key numbers | File |
|---|---|---|---|
| Probe (each channel 10 deg) | **PASS** | left hip +10 -> +9.3; left knee -10 -> -8.9; right channels 0.0-0.2 | `smv_probe_L_20261125_153546_serial.log` |
| Ramp 1 deg/s | **PASS** | slope hip 0.950, knee 1.044; linearity max 0.54 / 1.28 deg; hysteresis max 0.88 / 1.34 deg; missed steps 0 of 50 / 2 of 89 | `smv_ramp_L_20261125_153738_*` |
| T4 rest hold 60 s | Steadiness **PASS**, knee rest PASS, hip absolute FAIL (camera offset) | jitter 0.17 / 0.43 deg; knee rest -2.0 deg; hip reads +8.6 | `smv_t4_L_20261125_154118_*` |
| T5 joint steps | Hip **PASS** (slope 0.97, worst step 1.0 deg); knee scored FAIL | in T5's knee phase the hip is 30 deg forward and the **foot leaves the camera picture** (`t5_left_foot_out_of_frame.jpg`), so those steps are unmeasured; the ramp measured the same knee 1:1 | `smv_t5_L_20261125_153636_*` |
| T6 E-STOP | LIMP + LOCKED **PASS**; timing 229 ms vs 200 | includes ~100 ms camera latency and the Bluetooth link (~50 ms more than USB; the right leg on USB measured 181 ms) | `smv_t6_L_20261125_154254_*` |

**Found and fixed on the left leg:**
- Plugs: left hip on **C2**, left knee on **C4** -> `JOINT_CONNECTOR = {2, 4, 1, 3}` (uploaded over USB, firmware `85e4cc61`).
- Directions: the **left hip** runs the other way, the left knee is normal -> `SERVO_DIR = {-1, +1, -1, +1}` in
  `config.h`, **NOT uploaded yet** (needs USB = robot down). Set live for the tests with `pset rev_lh 1` (lost at
  power-off). Before this fix the rest pose had both hips back (left reads "+7.5" while sitting 7.5 deg back).
- An earlier left T5 that "passed" ran with forward set the wrong way (image right) and the hip reversed; it is void.
- Left hip pivot fitted 64 px above the green sticker (`fit_hip_pivot.py`, rms 0.56 px); remaining hip gain 1/1.14
  (`smv_markers_left_leg.json`). Left hip zero 1361 us is unverified (the absolute hip angle reads +8.6 deg, the same
  camera-offset size as the right hip, so no clear zero error).

**Left-leg next:** upload `config.h` (left hip reversed) the next time the robot is down; move the camera back (or
lower) so the foot stays in view with the hip 30 deg forward, then rerun T5; measure the camera latency
(`track_joints.py latency`) so T6 can be scored without it.


### Left leg, gait tests (evening, Bluetooth, new firmware)

Firmware `biped_walker 130052 29c3a75b` installed **over Bluetooth** (OTA, 378 s): adds the `tq` joint stream (the
robot sends its commanded angles and gait phase over Bluetooth about 10 times a second, so T7-T11 can be scored
without USB) and the left-hip direction (`SERVO_DIR {-1,+1,-1,+1}`). To fit an OTA next to the running program the
backup LQR table (k_set 1, 10 KB) is left out (`USE_LQR_BACKUP 0` in config.h; the main table is unchanged).

| Test | Result | Key numbers |
|---|---|---|
| T7 / T9 unlock and rest glides | **PASS** | 0.96 s / 0.94 s; overshoot 0.0 / 0.5 deg; final error -0.1 / -0.0 deg |
| T8 gait, 6 cycles, balance off | follows the gait; scored FAIL on timing | stop to standing 0.94 s (PASS); at the best-fitting delay (0.44 s): hip RMS 7.3 deg, knee 11.0 deg (bias removed) |
| T10 keep-alive lock | locks by itself | "locked: no keep-alive" 3.43 s after the PC's last message, measured end to end over Bluetooth (robot timer 3.0 s); limit 3.3 s - see below |
| T11 gait with balance on, 3 cycles | follows the gait; scored FAIL on timing | stop to standing 1.32 s (PASS); at the best-fitting delay (0.33 s): hip RMS 4.9 deg, knee 6.6 deg (bias removed); no fall |
| T12 endurance | not run (as asked) | |

**Bluetooth timing limits these numbers.** The joint-stream lines queue behind the status lines in the robot's
Bluetooth send buffer and reach the PC 0.42 s late on average (up to 1 s). Each carries the robot's own millisecond
time, but aligning robot and PC clocks over that jitter leaves about 0.2 s of uncertainty, which at gait speeds
(about 300 deg/s in the swing) is the main error source. The scorer's built-in RMS does not align for it, hence
the FAIL rows; the aligned numbers above are the fair comparison (right leg, USB: about 3.5 / 4.5 deg). The same
applies to T10: 3.43 s includes the link both ways. For tighter numbers: lower the robot's Bluetooth traffic
during gait tests (status lines off while tq is on) or time-stamp the camera against the robot with a visible event.


## Readiness for the floor (end of session, 2026-11-25)

**Not formally ready**: the spec's exit criterion (T0-T12 pass on both legs in one session with no hardware or
settings change afterwards) is not met - wiring, directions, knee zeros and firmware all changed during this
session, which was its purpose. Solid: every joint moves the right way 1:1 (ramps, no missed steps), E-STOP works,
glides OK, gait followed in the air, `s` stops within a step, keep-alive lock works.

Open before a floor walk, most important first:
1. **Balance sign not checked** (T11 in the air can't show it; the Bluetooth stream has no `du`). Hold the robot
   upright balancing (`b`), tilt it forward by hand: the legs must correct against the tilt.
2. **Hip zeros not verified**: both hips read 8-9 deg off on camera (mostly the hidden-axis camera offset, not
   provably); the left hip reads 9 deg further forward since the OTA build. Check both with a protractor in the
   rest pose (+7.5 / -7.5).
3. **Knee range clipped** to about -85.5 deg (zeros 1500): less swing-foot clearance. Refit the shins 3 teeth or
   watch toe clearance.
4. **psave hangs**: settings live only in config.h.
5. Not run: T12 endurance (servo heat), T0-T3 manual checks, left T5 knee phase (foot out of view).
6. Backup LQR table (k_set 1) is out of the current build (USE_LQR_BACKUP 0).

Firmware on the robot at the end: `biped_walker 130052 29c3a75b` (OTA), config.h = this commit's: wiring
{lh C2, lk C4, rh C1, rk C3}, SERVO_DIR {-1,+1,-1,+1}, zeros {1361, 1500, 1361, 1500}, IMU orientation built in.
**Keep the servo plugs where they are when reassembling** - the wiring map depends on it.

## Next

1. Two blue stickers on the chassis, re-pick, then rerun T4 and T8 for absolute accuracy (and drop the hip gain).
2. Diagnose the `psave` hang (OpenOCD halt during a save).
3. Left leg: refit, check its plugs (C4 / C2 assumed), run T4-T8 on it with the camera on the other side.
4. T10 keep-alive, T11 balance-on gait, T12 endurance.
5. Optionally refit the shins 3 teeth to get the full -90 deg knee range back.
