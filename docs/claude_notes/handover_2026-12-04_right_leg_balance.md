# Handover: right-leg balance work, 2026-12-04 about 11:00

Written for the model that takes this chat over. Everything here is also in `abc-biped-cad-state.md` (entries
"2026-12-04 09:08" to "10:08"), run by run; this is the short version. Check claims against the code before relying on them.

## Where things stand

- **Goal the user set this morning:** "focus on the right foot balance and not have to walk a step first".
- **Robot now:** in calibration mode (`cal`), locked, right hip 0 / right knee 0 / left hip -15 / left knee 0. The user is
  nudging the right leg's servo zeros **in the app themself**. Do not send anything to the robot until they say so.
- **MATLAB app:** open, MATLAB PID 24204, started 10:56 by the Python-port session (`local_2b02592a-3aaf-43d3-ba14-c8fccb93e56d`),
  **not by this session: never stop it.** Only one program can hold the robot's Bluetooth link at a time.
- **Zeros file:** `pc_controller/zeros_for_firmware.txt` is still the 2026-12-03 one ({1315, 1467, 1198, 1467}). When the user
  says "upload the firmware with the zeros from the app": put its line into `firmware/biped_walker/config.h` (old values and
  date in the comment), build, ask before installing.

## Firmware on the robot

`biped_walker 144244 754d5ffb`, built 2026-12-04 09:55, table set 18 (Bd48), installed over USB (COM7). Against yesterday's
`2d86bbd3` it has two changes, both switches in `config.h`:

| Switch | Value | What it does |
|---|---|---|
| `START_RIGHT_FOOT_AHEAD` | 1 | Starts (and resets) in the mirrored standing pose, right foot ahead; the first `w` stands on the RIGHT leg. `cal` and the hip-order check of `q` follow that order. `home` still means left foot ahead. |
| `GLIDE_BAL_FROM` | 0.5 | The balance fades in from the middle of the unlock glide instead of after it. |

Build: `arduino-cli compile --fqbn arduino:samd:nano_33_iot --build-property "compiler.cpp.extra_flags=-DGAIT_TABLES=18" firmware/biped_walker`.
Install: USB only, after the user says the Nano is out of the carrier and plugged in; read back `ver`, `p`, `pget ori`, `i`.

## What the morning's runs showed

Seven right-foot-ahead attempts with `pc_controller/tests/first_walk.py` (logs in `pc_controller/tests/logs_cam/first_walk_20261204_*`):

| Time | Rest pitch | After the unlock | Step |
|---|---|---|---|
| 09:43 | -0.6 | stood | not reached (one stray battery reading, 2.12 V) |
| 09:45 | -0.6 | stood | **held 3 s on the right leg**; 7.4 Hz shake in the balance loop, growing 3 -> 12 deg |
| 09:49 | -0.1 | fell forward in the glide | - |
| 09:52 | -0.5 | fell forward (glide slowed to 2.5 s: my idea, wrong) | - |
| 09:57 | -0.6 | stood (first run with `GLIDE_BAL_FROM`) | fell forward at the lift (notch 7.0 Hz) |
| 10:00 | +0.7 | stood at +5.5 deg | fell forward in the 1 deg lean |
| 10:03 | -1.1 | stood level | standing swung slowly and grew; the script's contact loop jumped the knee trim 4.7 deg; fell backward |

- Whenever the right leg carries the balance it does worse than the left doing the mirror-image job (standing, one-leg
  hold, the step). Commands and gain table are mirror images, so the difference is hardware. Not measured which part.
- The gyro notch for the step is at 5.45 Hz; the shake measured 7.4 Hz (right hold) and 6.6 Hz (one left hold). A notch at
  7.0 Hz has not been tested on a hold yet.
- Proposed and not answered: compare the four servos' responses with the robot hung in the air (same small move on each
  joint, filmed, `tests/track_joints.py`). The user chose to look at the right leg's zeros first.
- Hands: the user has not said whether a hand touched the robot in the 09:45 hold or the runs after it. Ask before
  counting any of them.

## The command that produced the 09:45 hold

Run from `pc_controller`, only after the user says the robot is stood up and ready:

`python tests/first_walk.py --k-scale 0.75 --pset fade=0.15 --pset k_knee=1 --pset s_trim=0.6 --pset acc_tau=5 --pset notch_q=2 --notch-walk 5.45 --pset phi_scale=0.5 --pset stop_ph=1.74 --pset phi_out=4 --pset phi_fin=0 --auto-trim 6 --trim-walk 1.0 --trim-keep --contact-target -20.5 --stand-qsum 6.16 --lean-after 0 --walk-s 1.0 --pause-s 3 --hold-lock --steps 1 --end-s 4 --cycle-s 6.96 --cycles 10 --max-tilt 45 --stand-ph 0.353517`

It locks on one leg at the end: the user must catch the robot. New options added today: `--stand-level <deg>` (level the
stand with the knee trim after the unlock), `--rest-swap` (obsolete with this firmware: do not use). The battery guard now
needs the reading below 3.4 V for 0.7 s.

**Known fault to fix before more holds:** the first-step contact loop in `first_walk.py` has no small step limit (it set
`k_trim` from -0.70 to +4.00 in one go at 10:03). The step-2 loop has one (gain 0.4, step 0.4 deg).

## Other things changed today (all uncommitted)

- `pc_controller/+biped/WalkSeqTab.m`: a gyro calibration refused as "moving" is asked again (up to 4 tries); `SimLink.m`
  `GyroMoved`; `tests/test_walkseq.m` 19 checks, all pass. The port session has mirrored it.
- `pc_controller/sequences/right_leg_hold_rest_swapped.txt`: one-off test file from 09:22, obsolete with this firmware.
- MATLAB crashed once (09:26, access violation inside MATLAB's own libraries) during a run from the app.
- Scratch tool, not in the repo: a Bluetooth command sender in this session's scratchpad (`ble_send.py`).

## Rules that stay in force

- No run on the real robot until the user says, in this chat, that it is stood up and ready; ask before every run.
- Never call a floor trial a success from telemetry alone: ask whether a hand touched it.
- One change per run; measure before proposing a fix.
- Firmware installs: ask the user to take the Nano out and plug it into USB.
- Commit and push only when asked (no-reply email, co-author line). Main is 4 commits ahead of origin; nothing pushed.
- Never stop MATLAB processes this session did not start; never kill python by image name.
- Do not use `psave`. The team folder `C:\Users\drago\Documents\capstone 3d printed parts` is read-only.
- App changes in `pc_controller/` go to the Python-port session as a parity note.
- Do not suggest stopping for the night. Use they/them.
