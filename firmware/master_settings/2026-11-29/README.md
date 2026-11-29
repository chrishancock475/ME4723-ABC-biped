# Master copy of this robot's settings, 2026-11-29

A snapshot of the settings that were on the robot on 2026-11-29 at 14:05, when it stood steady in the rest pose. Use it as a sanity check: if the robot behaves oddly later, compare what is on it with this folder.

**Do not edit these files.** A later set of settings gets its own dated folder.

## What is here

| File | What it is |
|---|---|
| `config.h` | The exact `firmware/biped_walker/config.h` the installed firmware was built from |
| `biped_walker_f5e63653.bin` | The installed program itself (136,312 bytes, CRC32 `f5e63653`). It can be put back with the app's **Update firmware...** or `pc_controller/tests/ota_upload.m` |
| `zeros_for_firmware.txt` | The servo zeros as the app's Servo zeros tab wrote them |

## The settings that belong to this robot

| Setting | Value | How it was found |
|---|---|---|
| Firmware | `ver biped_walker 136312 f5e63653 Nov 29 2026 13:56:15`, tables `light legScale 1.00 lqr 2.00 stand-only` (`GAIT_TABLES 1`) | USB install, 2026-11-29 13:57 |
| Servo zeros `SERVO_ZERO_US` (left hip, left knee, right hip, right knee) | `{1458, 1555, 1308, 1467}` µs | Set by hand in the app's Servo zeros tab, each leg straight down by eye, robot held, 2026-11-29 13:54 |
| Servo directions `SERVO_DIR` | `{-1, +1, +1, -1}` | 2026-11-25 |
| Wiring | left hip C2, left knee C4, right hip C1, right knee C3 | 2026-11-25 |
| Rest pose `REST_POSE_Q_DEG` | `{7.5, 0, -7.5, 0}`° | 2026-11-25 |
| IMU axes `IMU_AXES` (forward, up, left in sensor axes) | `{0.0078, -0.9993, -0.0374}`, `{-0.0179, -0.0376, 0.9991}`, `{0.9998, 0.0071, 0.0182}` | Forward: robot lying flat on its front, servos limp, gyro calibrated, 2026-11-29 13:35. Up and left: from the 2026-11-25 calibration, made square to the new forward |
| Gyro scale `GYRO_SCALE` | `{1.0168, 0.9864, 1.0027}` | 2026-11-14, this Nano |
| Shake settle | `SETTLE_AUTO 1`, `SHAKE_ON_DPS 5.0`, `SETTLE_ON_RESET 1` | 2026-11-29 |
| Motor Carrier firmware | custom 0.3v (`firmware/carrier_d11`) | not changed today, not read back today |

## Readings to compare against

Taken over Bluetooth with the gyro calibrated (`g` answered `ok g`, and `wig ?` showed `gyro ok`).

| Pose | Reading |
|---|---|
| Standing free in the rest pose, locked, balance off (2026-11-29 14:05, 20 s) | pitch **+2.8°**, roll **−0.4°**, shake 0.1 °/s |
| Lying flat on its front, servos limp (2026-11-29 13:45, before the Nano was reseated for the last USB install) | pitch **90.1°**; roll is not defined in this pose and reads noise |
| `pget zero0` to `zero3` | 1458, 1555, 1308, 1467 |
| `pget ax_fx` | 0.0078 |

## How to run the sanity check

1. Switch the robot on standing still and connect.
2. Send `ver`. A different CRC means a different program is on the robot.
3. Send `pget zero0` to `pget zero3` and compare with the table.
4. Send `g`, wait for `ok g`, then read the pitch standing in the rest pose. It should be near +2.8°.
5. Lay the robot flat on its front with the servos limp (`x`). The pitch should read 90° within about half a degree.

Expect a few tenths of a degree of difference in steps 4 and 5 whenever the Nano has been taken out of the carrier and put back: it does not seat at exactly the same angle each time. A difference of several degrees means the zeros, the legs' fit on the servo horns, or the calibration have changed.

## Limits of this snapshot

- The servo zeros were set by eye. They were not measured with the camera.
- The sideways (roll) zero was not re-measured today.
- The balance was not switched on with these settings, and the robot has not walked.
- The servo shake is not solved (`docs/claude_notes/servo-shake-research.md`); the settle move in this firmware only stops it when it starts.
