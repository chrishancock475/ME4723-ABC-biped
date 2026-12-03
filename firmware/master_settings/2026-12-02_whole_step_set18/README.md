# Whole step, hands-off, with a standing landing: 2026-12-02 23:26

The first run in which the robot lifted a leg, balanced on one foot (about 7 s), set the foot down and stayed standing, with no hand on it (user: "Yes, hands off"). One run; not yet repeated.

| | |
|---|---|
| Firmware | `biped_walker_set18_Bd48_23df6484.bin` (143,012 bytes), `-DGAIT_TABLES=18`: gait `Bd48` = `Lt3` with the step cut from 51 to 48 mm. Start-up line `tables bal_Bd48 legScale 1.00 lqr 6.00 arc 30` |
| Servo zeros | `{1282, 1467, 1209, 1489}` (app, 2026-12-02 21:29), in `config.h` |
| Feet | rev J shins (105-J), tab as built; hip supports 108-D |
| New loops (`cc_*`, `ld_*`) | off |
| Battery | 4.2 V |

Command:

```
py -3 pc_controller/tests/first_walk.py --k-scale 0.75 --pset fade=0.15 --pset k_knee=1 --pset s_trim=0.6 --pset acc_tau=5 --pset notch_q=2 --notch-walk 5.45 --pset phi_scale=1 --pset stop_ph=1.74 --pset phi_out=4 --pset phi_fin=0 --auto-trim 6 --trim-walk 1.0 --trim-keep --contact-target -17.3 --stand-qsum 6.16 --lean-after 0 --walk-s 1.0 --pause-s 4 --end-s 4 --cycle-s 6.96 --max-tilt 45 --stand-ph 0.353517
```

What the script does around the firmware: restarts the robot if it has not been restarted since the last trial, measures the gyro bias once the robot stands still, leans the standing robot until the front foot's contact reads -17.3 mm on the sole (0.5 deg of lean in this run), and takes that lean out when the roll shows the leg is up.

Telemetry after the step command: lift 1.35 s; one leg 2.0 to 8.2 s (roll -6.0, pitch -2.7 rising to +1.7); foot down 8.5 s at pitch 0.0; standing +4.7 to +5.6 deg for 8 s (a wobble of about 0.4 deg); locked by the script. Files here: the serial log and the recorder's last 2.55 s. Video: `pc_controller/tests/logs_cam/first_walk_20261202_232604.mp4` (not copied, large).

Open: the 5 deg forward lean after the landing; repeatability; a second step from the mirrored stance.
