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
  measurement gain of 1/1.5** is applied (`hip_gain` in `smv_markers_used.json`). It was checked independently: the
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

## Next

1. Two blue stickers on the chassis, re-pick, then rerun T4 and T8 for absolute accuracy (and drop the hip gain).
2. Diagnose the `psave` hang (OpenOCD halt during a save).
3. Left leg: refit, check its plugs (C4 / C2 assumed), run T4-T8 on it with the camera on the other side.
4. T10 keep-alive, T11 balance-on gait, T12 endurance.
5. Optionally refit the shins 3 teeth to get the full -90 deg knee range back.
