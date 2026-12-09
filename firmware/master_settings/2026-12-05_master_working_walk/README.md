# Master backup copy: the working walk, 2026-12-05

Saved at the user's word on 2026-12-05 ("save all the settings from the last successful walking run as the master
backup copy"). It is everything needed to put the robot back to the state of its last successful walking run:
**2026-12-05 22:58**, the walk loop started from the MATLAB app, three steps, Stop pressed during the third, the step
completed, the robot left standing and locked (`last_successful_run/`).

**Do not edit these files.** A later set of settings gets its own dated folder.

## What is here

| File / folder | What it is |
|---|---|
| `biped_walker_d5d5ddc5.bin` | The program on the robot (148,468 bytes; `ver` reads `biped_walker 148468 d5d5ddc5 Dec 5 2026 22:41:03`). Install over USB with the Nano out of the carrier (it is over the Bluetooth update limit of about 139 KB) |
| `config.h` | The `firmware/biped_walker/config.h` it was built from, with the servo zeros |
| `firmware_source/` | Every `.ino` and `.h` of `firmware/biped_walker/` as built (table set 18, `-DGAIT_TABLES=18`). The source was not committed to git when this was saved |
| `zeros_for_firmware.txt` | The zeros as the app wrote them on 2026-12-05 22:17 |
| `sequences/walk_button.txt` | What the app's Walk button sends (settings, 8 s of settling, then `w`) |
| `sequences/working_walk_loop.txt` | The same walk from a locked robot, as the Walk sequence tab ran it at 22:58 |
| `sequences/working_walk.txt` | The same with `w 4` (four steps) |
| `last_successful_run/` | The 22:58 run: the sequence as sent, the run log (every command and reply), telemetry, flight recorder, summary |

## The robot

- Chassis 101-J, offset shins (105-L left / 111-B right), rocker soles R200 with the offset tabs, Goteck GS-D9025MG servos.
- **Servo zeros [us]: left hip 1315, left knee 1467, right hip 1198, right knee 1489.** The right knee was moved +22 us
  (2.0 deg back) on 2026-12-05 after it had drifted; with the old value the right leg's carry fell 5 times in 12.
- IMU orientation calibrated (`ori 1`). Default stand: right foot ahead (`start_r 1`).
- Hard, flat floor only. It does not work on a carpet.

## Settings of the walk

None of these is saved on the robot: the sequence sends them before every walk, so a USB install (which erases the saved
parameters) loses nothing. Firmware defaults apply to everything not listed (predictor on: `pred_c` 0.2, `pred_ms` 10).

| Setting | Value | | Setting | Value |
|---|---|---|---|---|
| `k_scale` | 0.75 | | `sq_phl` | 0.25 |
| `fade` | 0.15 | | `sq_phr` | 0.25 |
| `k_knee` | 1 | | `sq_land` | 4 |
| `s_trim` | 0.6 (until `ch_on 1`) | | `fin_s` | 3 |
| `acc_tau` | 5 | | `sq_lout` | -1 |
| `notch_q` | 2 | | `sq_lean` | 1 |
| `notch2_f` | 5.45 | | `ch_tol` | 2.5 |
| `notch2_q` | 2 | | `sq_rate` | 10 |
| `stop_ph` | 3.38 | | `ch_r` | 0.1 |
| `phi_out` | 4 | | `ch_tl` / `ch_tr` | -20.5 / -23.5 |
| `phi_fin` | 0.5 | | `ch_qs` | 6.16 |

Order: settings, gyro calibration (`g`) with the robot still, unlock (`u`), 9 s standing, `ch_on 1`, 2 s, `w`
(steps until `s`) or `w N`. What each setting does and why it has this value:
`../2026-12-05_working_walk_four_steps/README.md`.

## Readings to check a robot against

From the runs with these settings on the hard floor (17 steps, 22:27 to 22:58):

| Reading | Right step (standing on the right leg) | Left step |
|---|---|---|
| Carry, forward peak of the pitch | +0.2 to +1.7 deg (over +3 it tips) | -1.0 to +3.0 |
| Carry, furthest back | -6.8 to -9.1 | -4.0 to -6.8 |
| Roll in the carry | +2.0 to +4.4 | -3.9 to -5.5 |
| Pitch at the end of the finish move | -2.0 to -3.7 | +0.9 to +1.3 |
| Stand before the step | pitch -0.1 to +0.2, roll -0.2 to +0.2 | pitch -1.3 to +0.1, roll -0.7 to +0.1 |

Standing auto-trim `k_trim` after 6 s: +0.4 to +0.9 deg (on a carpet it read -3.8). Battery 3.93 to 4.01 V.
A step takes about 11 s; the stand between steps 5 to 16 s.

## To restore

1. Nano out of the carrier, on USB: `arduino-cli upload -p <port> --fqbn arduino:samd:nano_33_iot --input-dir <a folder holding biped_walker.ino.bin = this .bin>`,
   or build `firmware_source/` with `arduino-cli compile --fqbn arduino:samd:nano_33_iot --build-property "compiler.cpp.extra_flags=-DGAIT_TABLES=18"`.
2. Read back `ver` (148468 d5d5ddc5), `p` (zeros 1315, 1467, 1198, 1489), `pget ori` (1), `pget pred_c` (0.2).
3. Copy `sequences/*.txt` to `pc_controller/sequences/` if they have changed, and run `working_walk.txt` from the app.

## Limits of this record

- Tally with these settings and zeros: 17 steps completed of 17 counted (one fall, on a crack in the tiling, left out
  at the user's word), six in a row at most. Hands-off under the user's standing rule; the videos were not viewed.
- The parameters saved on the robot were not read out for this copy; the walk does not use them.
- The horn mounts have 1 to 2 deg of play (the user's estimate), and the zeros drifted within a day.
