# IMU calibration, backup Nano lying flat on the floor (2026-12-07): NOT IN USE

**Do not apply this to any board unless the user says so** (user, 2026-12-07: "save this imu calibration seperately and
do not use it unless I tell you"). Nothing was changed or saved on the backup Nano or on the robot's Nano.

## What was measured

- Board: the backup Nano 33 IoT, alone on USB (COM10), lying flat on the floor, not in the carrier.
- Firmware on it: `biped_walker 147532 1725371e Dec 5 2026 16:00:35`, `ori 1`, `acc_tau 1`.
- Gyro bias (`g`): accepted 3 times in a row (the board was still). The firmware does not print the bias and does not
  keep it: it is measured again at every switch-on and at every `g`, so there is no bias value to store.
- Tilt the board reports lying flat, with its present axes, 20 readings over 18 s after the `g`:
  **pitch -0.3 deg, roll +0.5 deg** (every reading the same; the printout has 0.1 deg steps).

## Settings on the backup Nano at the time (unchanged)

| | x | y | z |
|---|---|---|---|
| forward (`ax_fx/fy/fz`) | 0.0078 | -0.9993 | -0.0374 |
| up (`ax_ux/uy/uz`) | -0.0179 | -0.0376 | 0.9991 |
| left (`ax_lx/ly/lz`) | 0.9998 | 0.0071 | 0.0182 |
| gyro scale (`gs_x/y/z`) | 1.0168 | 0.9864 | 1.0027 |

## The calibration this gives ("flat on the floor = level")

Gravity in sensor axes with the board flat, worked out from the tilt above and the axes above:
up = (-0.0266, -0.0429, 0.9987). A flat board cannot give the forward direction, so forward is the present one with
its part along the new up taken out.

```
pset ax_fx 0.0079    pset ax_fy -0.9991    pset ax_fz -0.0427
pset ax_ux -0.0266   pset ax_uy -0.0429    pset ax_uz 0.9987
pset ax_lx 0.9996    pset ax_ly 0.0068     pset ax_lz 0.0269
```

Effect if it were used on this board: the pitch reads 0.3 deg more forward and the roll 0.5 deg lower than now
(flat reads 0.0 / 0.0).

## Limits

- It belongs to this board only. The robot's Nano has its own sensor and its own axes.
- It is worked out from readings with 0.1 deg steps, so it is good to about 0.1 deg, not better.
- The floor was not checked for level (no 180 deg turn), so a floor slope is inside the numbers.
- "Level" here is the bare board flat on the floor, not the torso of the assembled robot.
