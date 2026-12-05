# Continuous walking: test procedures for phases 0 and 2 (prepared 2026-12-04, none run yet)

Plan and reasons: `docs/PLAN_continuous_walking.html`. Rules for every floor run: the person at the robot says it is
stood up and ready first; one change per run; ask whether a hand touched it; record the run in
`docs/claude_notes/abc-biped-cad-state.md` with its log folder.

## What is ready

| Item | Where | Checked |
|---|---|---|
| Firmware: `start_r`, contact hold (`ch_*`), step sequencer (`w N`, `sq_*`) | `firmware/biped_walker` (README section "Start side, contact hold and step sequencer") | builds, 147,260 B; not on the robot |
| App: `wait_event`, `ev seq` handling, contact step limit 0.6 | `pc_controller/+biped/WalkSeqTab.m` | `tests/test_walkseq.m` 23 of 23, controller and teaching tests pass |
| Sequences | `pc_controller/sequences/phase0_hold_right_held.txt`, `phase0_hold_left_held.txt`, `phase2_stop_and_go.txt` | parse without mistakes; not run |
| Script: `--start-side L|R`, `--seq N`, `--contact-step` | `pc_controller/tests/first_walk.py` | compiles; not run |
| Hold comparison | `pc_controller/tests/hold_report.py` | on the holds of 12-03 and 12-04 |
| Servo step response, leg against leg | `pc_controller/tests/servo_compare.py` | on the probe run of 2025-11-25 15:35 |

## Step 1: one firmware install (USB) for everything

1. When the right-leg zeros are set in the app: copy the `SERVO_ZERO_US` line of `pc_controller/zeros_for_firmware.txt`
   into `firmware/biped_walker/config.h` (old values and the date in the comment).
2. Build: `arduino-cli compile --fqbn arduino:samd:nano_33_iot --build-property "compiler.cpp.extra_flags=-DGAIT_TABLES=18" firmware/biped_walker`
3. Nano out of the carrier, on USB (COM7): `arduino-cli upload -p COM7 --fqbn arduino:samd:nano_33_iot firmware/biped_walker`
4. Read back over USB: `ver` (tables bal_Bd48), `p` (the new zeros), `pget ori` (1), `pget start_r` (1), `pget ch_on` (0).

## Step 2 (phase 0): servo step response, robot hung in the air

The probe moves each joint 10 deg and back in calibration mode; its hip moves assume LEFT foot ahead, so switch first.
1. Robot hung in the air, connected over Bluetooth (app closed). Send `x`, `pset start_r 0`, `r` (any Bluetooth sender).
2. Camera on the right leg's side: `python pc_controller/tests/smv_ble.py probe --leg R --forward right --camera 1`
3. Camera on the left leg's side: `python pc_controller/tests/smv_ble.py probe --leg L --forward left --camera 1`
4. `python pc_controller/tests/servo_compare.py pc_controller/tests/logs_cam/<left base> pc_controller/tests/logs_cam/<right base> --out docs/claude_notes/servo_compare_<date>.md`
5. Look for: delay, rise or overshoot of the right hip / knee unlike the left; play over 0.5 deg.
6. Put `start_r` back: `x`, `pset start_r 1`, `r` (or restart the robot).

## Step 3 (phase 0): held one-leg holds, both legs

In the app's Walk sequence tab (or `first_walk.py`, below). Hand around the robot, catch it at the lock.
1. `phase0_hold_right_held.txt`, run once.
2. `phase0_hold_left_held.txt`, run once (lift the robot at the 2 beeps, stand it down after the single beep).
3. `python pc_controller/tests/hold_report.py <right run>/recorder.csv <left run>/recorder.csv`
4. Done when the two legs agree within 1 deg in roll and pitch and neither shows a growing knee swing. If the right one
   still grows: change ONE thing per hold on the line marked CHANGE (the notch: try the measured frequency, 7.4 Hz).

Same holds with the script instead of the app (from `pc_controller`):
`python tests/first_walk.py --start-side R --k-scale 0.75 --pset fade=0.15 --pset k_knee=1 --pset s_trim=0.6 --pset acc_tau=5 --pset notch_q=2 --notch-walk 5.45 --pset phi_scale=0.5 --pset stop_ph=1.74 --pset phi_out=4 --pset phi_fin=0 --auto-trim 6 --trim-walk 1.0 --trim-keep --contact-target -20.5 --stand-qsum 6.16 --lean-after 0 --walk-s 1.0 --pause-s 3 --hold-lock --steps 1 --end-s 4 --cycle-s 6.96 --cycles 10 --max-tilt 45 --stand-ph 0.353517`
and the same with `--start-side L`.

## Step 4 (phase 2): stop-and-go with the firmware sequencer

1. `phase2_stop_and_go.txt` as shipped (`w 2`, targets -20.5 left / -23.5 right, rotation half / quarter, landing 4 s,
   finish 3 s). First run with a hand around the robot.
2. Script equivalent: `python tests/first_walk.py --seq 2 --k-scale 0.75 --pset fade=0.15 --pset k_knee=1 --pset s_trim=0.6 --pset acc_tau=5 --pset notch_q=2 --pset notch2_f=5.45 --pset notch2_q=2 --pset stop_ph=3.38 --pset phi_out=4 --pset phi_fin=0 --pset sq_phl=0.5 --pset sq_phr=0.25 --pset sq_land=4 --pset fin_s=3 --auto-trim 6 --contact-target -20.5 --contact-target-2 -23.5 --stand-qsum 6.16 --end-s 4 --max-tilt 45`
3. Ladder, hands-off counts only: `w 2` until 3 in a row, then `w 4`, then `w 6`.
4. Then shorten, one setting per run, each first checked in the sim with the leg-contact check: `fin_s 1.5`, then
   `sq_land 2`, then `phi_out 2`.
5. Done (Target A): 6 steps, 3 on each leg, hands-off, in 4 of 5 tries, at 10 s or less per step.

## Not prepared here

- Phase 1 (make the sim predict the robot) and phase 3 (continuous walking): sim work in `analysis/`, proposed as its own task.
- The sequencer's settle check, lean timing and lift detection are new code that has only been compiled: the first run
  is its test. If it misbehaves, `s` ends it with the robot standing, and the PC's own procedure (`two_step.txt`) is unchanged.
