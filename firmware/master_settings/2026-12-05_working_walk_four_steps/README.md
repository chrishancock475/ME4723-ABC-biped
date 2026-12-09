# The working walk: four steps with the step sequencer (2026-12-05)

Saved at the user's word ("save this as the working walk version") after two runs in a row that took four steps each
and ended standing, hands-off, on a hard floor: 22:27 and 22:32, 8 steps of 8. Two runs is a small sample; before
the right-knee zero was corrected the same settings fell in the right leg's carry 3 times in 5.

- **Robot:** offset shins (105-L left / 111-B right), zeros **1315 / 1467 / 1198 / 1489** (right knee +22 us = 2.0 deg
  back, set by the user in the app at 22:17; `zeros_for_firmware.txt`).
- **Firmware:** `biped_walker 148156 6a623038 Dec 5 2026 22:19:19`, table set 18 (`bal_Bd48`), built with
  `-DGAIT_TABLES=18`; `biped_walker_6a623038.bin` and `config.h` here. It has the self-motion predictor on by default
  (`pred_c` 0.2, `pred_ms` 10) and the step sequencer (`w N`). Install over USB (the Nano out of the carrier); a USB
  upload erases the saved parameters, which this walk does not need: every setting below is sent before each run.
- **Floor:** hard and flat. The robot does not work on a carpet.

## Settings (sent with `pset` before each run; nothing saved on the robot)

| Setting | Value | What it does |
|---|---|---|
| `k_scale` | 0.75 | balance gain scale |
| `fade` | 0.15 | balance fade-in [s] |
| `k_knee` | 1 | |
| `s_trim` | 0.6 | knee auto-trim while standing, until the contact hold is on |
| `acc_tau` | 5 | |
| `notch_q` / `notch2_f` / `notch2_q` | 2 / 5.45 / 2 | notch filters (the second one only during a step) |
| `stop_ph` | 3.38 | halt late in the landing |
| `phi_out` | 4 | |
| `phi_fin` | **0.5** | half the chassis rotation kept in during the finish move (0: fell backward 3 of 6) |
| `sq_phl` / `sq_phr` | **0.25 / 0.25** | chassis rotation standing on the left / right leg (left 0.5: the stand after it fell forward 3 of 4) |
| `sq_lean` / `sq_lout` | 1 / -1 | lean for the lift, lean once the foot is off [deg] |
| `sq_land` / `fin_s` | 4 / 3 | balance at the landing, finish move [s] |
| `ch_tol` | **2.5** | settled when the contact is within this [mm] (1: the settle often timed out) |
| `sq_rate` | **10** | settled when the pitch rate is under this [deg/s] (5: a 2 Hz stand wobble blocked it) |
| `ch_r` | 0.1 | contact hold speed [deg/s] (0.2 before; no effect seen either way) |
| `ch_tl` / `ch_tr` / `ch_qs` | -20.5 / -23.5 / 6.16 | contact targets [mm] with the left / right foot ahead |

Order of a run: settings, gyro calibration (`g`) with the robot still, unlock (`u`), 9 s of standing with the knee
auto-trim, contact hold on (`ch_on 1`), 2 s, `w 4`, wait for `ev seq done 4`, lock.

## How to run it

- **From the MATLAB app:** Walk sequence tab, open `pc_controller/sequences/working_walk.txt`, Run.
- **From the trial script** (from `pc_controller`; this is the command of the two runs):

```
python tests/first_walk.py --start-side R --seq 4 --k-scale 0.75 --pset fade=0.15 --pset k_knee=1 --pset s_trim=0.6 --pset acc_tau=5 --pset notch_q=2 --pset notch2_f=5.45 --pset notch2_q=2 --pset stop_ph=3.38 --pset phi_out=4 --pset phi_fin=0.5 --pset sq_phl=0.25 --pset sq_phr=0.25 --pset sq_land=4 --pset fin_s=3 --pset sq_lout=-1 --pset sq_lean=1 --pset ch_tol=2.5 --pset sq_rate=10 --pset ch_r=0.1 --auto-trim 6 --contact-target -20.5 --contact-target-2 -23.5 --stand-qsum 6.16 --end-s 4 --max-tilt 45
```

## The two runs

| | 22:27 (`first_walk_20261205_222740`) | 22:32 (`first_walk_20261205_223240`) |
|---|---|---|
| Battery | 4.00 V | 3.98 V |
| Step 1, right: carry / finish ended | +0.7 to -7.9 / -4.1 deg | 0.0 to -8.5 / -4.9 |
| Step 2, left | +2.3 to -6.5 / +1.6 | +3.0 to -6.0 / +1.4 |
| Step 3, right | +1.2 to -6.8 / -3.5 | +1.2 to -6.9 / -4.3 |
| Step 4, left | +2.0 to -6.3 / +1.5 | +1.8 to -6.1 / +1.6 |
| Stands between steps | 14.5, 10.9, 6.1, 9.7 s | 16.0, 13.7, 11.4, 10.7 s |
| End | `ev seq done 4`, standing +0.2 / -0.2 | `ev seq done 4`, standing +0.2 / 0.0 |

Serial logs and meta files of both runs are here. The videos are in `pc_controller/tests/logs_cam/` (not in git) and
have not been viewed by Claude; hands-off is under the user's standing rule ("assume no touch unless I say so").

## Known limits

- The stand must come within 4.5 deg of level for the contact hold to work; a stand that sits further out never
  settles (`ev seq fail settle`).
- A step takes about 11 s and the stand between steps 6 to 16 s.
- The margins are thin: the right carry tips forward if its forward peak passes about +3 deg (it peaked at 0 to +1.2
  in these runs).

## Later the same evening: plain `w` walks until stopped

`biped_walker_d5d5ddc5_walk_loop.bin` (`biped_walker 148468 d5d5ddc5 Dec 5 2026 22:41:03`, same tables, zeros and
settings) is the firmware above with one change: `w` without a number steps until `s`, a fall or a lock; `s` completes
the step under way first; `wc` is the bare gait clock. Installed 2026-12-05 22:45. Bench-tested on the bare Nano over
USB only; the two four-step runs above were made with `6a623038`. App sequence: `pc_controller/sequences/working_walk_loop.txt`.
