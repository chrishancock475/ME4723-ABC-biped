# Two landings in one run (2026-12-03 17:48)

Offset shins 105-L / 111-B, new left hip servo, firmware `2d86bbd3` (table `bal_Bd48`, zeros 1315 / 1467 / 1198 / 1467; the build is in `../2026-12-03_offset_shins_new_left_hip`). Hands-off: a hand was around the robot and, in the user's words, "I never touched it".

| Time from the first walk command | What |
|---|---|
| 0 to 8 s | step 1: lift on the left leg (1.3 s), carry, landing, 4 s balance |
| 8 to 10 s | move to the mirrored standing pose (right foot ahead); stood there 12 s |
| 22.4 s | step 2: walk command from the mirrored pose |
| 24 to 30 s | lift on the right leg, carry, landing, 4 s balance (resting 4.9 deg forward) |
| 30.4 s | move to the standing pose: fell backward at about 31.8 s |

Files: `first_walk_20261203_174859.mp4` (whole recording), `two_landings_20261203_174859_clip.mp4` (3 s before the first walk command to the fall, time stamped), `_serial.log` (commands, telemetry, the flight recorder of the last 2.55 s), `_meta.json`.

Command (settings only, no new firmware):

```
python pc_controller/tests/first_walk.py --k-scale 0.75 --pset fade=0.15 --pset k_knee=1 --pset s_trim=0.6 --pset acc_tau=5 --pset notch_q=2 --notch-walk 5.45 --pset phi_scale=0.5 --pset stop_ph=3.13 --pset phi_out=4 --pset phi_fin=0 --auto-trim 6 --trim-walk 1.0 --trim-keep --contact-target -20.5 --stand-qsum 6.16 --lean-after 0 --walk-s 1.0 --pause-s 4 --steps 2 --end-s 4 --cycle-s 6.96 --cycles 8 --max-tilt 45 --stand-ph 0.353517
```

What differs from the runs that fell: half the chassis rotation in the carry (`phi_scale 0.5`), no hold on one leg (the gait runs on to the landing, `stop_ph 3.13`), 4 s of balancing on each landing before the move to the standing pose, and the standing lean set before every step.
