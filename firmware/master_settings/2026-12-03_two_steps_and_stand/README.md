# First working two-step run (2026-12-03 18:54)

First run in which the robot took a step, moved to the mirrored standing pose, took the mirrored step and moved to the
standing pose again, without a fall. One run; whether a hand touched it is not yet confirmed by the user.

- **Robot:** offset shins (105-L left / 111-B right), new left hip servo, zeros 1315 / 1467 / 1198 / 1467.
- **Firmware:** `biped_walker 144124 2d86bbd3 Dec 3 2026 11:02:27`, table set 18 (`bal_Bd48`), as in
  `../2026-12-03_offset_shins_new_left_hip/`. Settings only, nothing installed for this run.
- **Command** (from `pc_controller`):

```
python tests/first_walk.py --k-scale 0.75 --pset fade=0.15 --pset k_knee=1 --pset s_trim=0.6 --pset acc_tau=5 --pset notch_q=2 --notch-walk 5.45 --pset phi_scale=0.5 --pset stop_ph=3.38 --pset phi_out=4 --pset phi_fin=0 --auto-trim 6 --trim-walk 1.0 --trim-keep --contact-target -20.5 --contact-target-2 -23.5 --release2-s 0.9 --phi-scale-2 0.25 --land-pitch -1.0 --stand-qsum 6.16 --lean-after 0 --walk-s 1.0 --pause-s 4 --steps 2 --end-s 4 --cycle-s 6.96 --cycles 10 --max-tilt 45 --stand-ph 0.353517
```

- **What differs between the two steps:** step 1 (standing on the left leg) runs half the chassis rotation, contact
  target -20.5 mm, lean taken out when the lift is seen. Step 2 (standing on the right leg) runs a quarter of the rotation
  (`--phi-scale-2 0.25`), contact target -23.5 mm, lean taken out 0.9 s after the start (`--release2-s 0.9`), and a forward
  lean of 1.0 deg before the last move (`--land-pitch -1.0`; the landing rested at -2.0).
- **Timeline:** step 1: lift seen 1.35 s, pitch to -11 with the rotation, landing rested -1.6 / roll 0.0; mirrored pose
  +1.1 / +0.5. Step 2: contact settled at -23.8 mm (knee trim +0.75); pitch within -1.4..+0.5 through lift and carry
  (the chassis hardly turns at a quarter), roll steady at +4.4, -5.9 at the touch-down; landing rested -2.0 / +1.1; last
  move ended standing at -2.8 / 0.0; locked by command.
- **Files:** `first_working_two_step_run_20261203_185443.mp4` (camera; the user: "save this video as the first working 2 step run"), `_serial.log`, `_meta.json`.
