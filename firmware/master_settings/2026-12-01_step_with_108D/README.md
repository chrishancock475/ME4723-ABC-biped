# Baseline: one step with hip supports 108-D, 2026-12-01 19:35

The firmware, settings and command with which the robot, with the stiffer hip supports 108-D and the left leg re-zeroed, took one step on its own and finished standing with the right foot forward. **One completed step out of two tries that day** (the 17:28 try fell forward in mid step). Keep it as the reference for the robot as it is now. It replaces `../2026-11-30_first_step/` as the thing to go back to: that folder's program has the old servo zeros.

**Do not edit these files.** A later baseline gets its own dated folder.

## What is here

| File | What it is |
|---|---|
| `biped_walker_dea0b000.bin` | The installed program (141,308 bytes, CRC32 `dea0b000`), built with `-DGAIT_TABLES=11`. Over the size for Bluetooth updates: install over USB |
| `config.h` | The `firmware/biped_walker/config.h` it was built from |
| `zeros_for_firmware.txt` | The servo zeros as the app wrote them at 16:54 |
| `first_walk_20261201_193503_*` | The completed step: everything sent and received, and the flight recorder (the last 2.55 s before the lock) |
| `first_walk_20261201_172801_*` | The fall at 17:28 with the same command, for comparison |

No video: the trials ran with `--no-video`.

## The robot

| Item | State |
|---|---|
| Parts | Assembly rev K with hip support legs **108-D** (screw holes moved 2 mm, fitted by the user on 2026-12-01 so that the hips sag less) |
| Firmware | `ver biped_walker 141308 dea0b000 Dec 1 2026 16:56:39`, `tables bal_K20F51 legScale 1.00 lqr 6.00 arc 30` |
| Servo zeros `SERVO_ZERO_US` | `{1282, 1467, 1198, 1467}` µs (app, 16:54; before: `{1348, 1665, 1198, 1467}`) |
| Battery | 4.09 V |
| Sideways lean on one leg | 5 to 7° in the completed step |

The firmware differs from the 2026-11-30 baseline in three ways: the servo zeros; Bluetooth advertises again after a disconnect and the robot reports falls (`ev fall`, `ev up`); and the tilt balance loop (`tb_kp`, `tb_kd`, `tb_max`, `tb_rate`), which is **off by default and must stay off**: at `tb_kp` 0.75 it made the standing robot sway with a growing 2.8 s swing and fall (19:29).

## The command

```
py -3 pc_controller/tests/first_walk.py --no-video --upright-deg 3 --k-scale 0.75 --pset fade=0.15 --pset k_knee=0.5 --pset s_trim=0.6 --pset tb_kp=0 --pset phi_scale=1 --pset stop_ph=3.1 --pset phi_out=4 --pset phi_fin=0.5 --auto-trim 8 --walk-s 1.0 --pause-s 1.5 --end-s 4 --cycle-s 6.96 --max-tilt 45
```

The gait, the balance and the sequence are those of `../2026-11-30_first_step/README.md`. `--upright-deg 3`: the robot rested 2.6° forward with the new zeros, just over the script's 2.5° default.

Standing only (no walk command, whatever the pitch):

```
py -3 pc_controller/tests/first_walk.py --no-video --upright-deg 3 --stand-only --k-scale 0.75 --pset fade=0.15 --pset k_knee=0.5 --pset s_trim=0.6 --pset tb_kp=0 --auto-trim 20 --cycle-s 6.96 --max-tilt 45
```

Do not use `--stand-max 0` for a standing trial: at 19:31 the pitch read exactly 0.0 and the script walked.

## What the two trials showed

Pitch / roll after the walk command:

| Time | 19:35, completed | 17:28, fell |
|---|---|---|
| 1.4 s, right foot lifting | +2° / −6° | −2° / −3° |
| 2.0 s | −2° / −5° | +2° / −4° |
| 2.3 s, carry | −15° / −6° | 0° / −5° |
| 2.6 s | −16° / −6° | +12° / +10°, falling |
| 3.2 s | −18° / −7° | |
| Pause at the landing | −9.5° / −4.3° | |
| Standing, right foot ahead | −0.3° / −0.8° | |

In the completed step the body leaned back with the chassis rotation; in the fall it did not. Why is not known.

The user watched both and confirmed the 19:35 step stood on its own.

## What it does not show

- **Not reliable yet:** one completed, one fallen, same command, same day.
- **One step, not walking.** The second step has not been tried.
- The robot reported `brown_out` as its reset cause at every connection from 19:26 on (earlier that day: `power_on`). Not looked into.
- The leg-contact check fails on the simulated runs of this gait (`analysis/results_physics/tilt_balance_tuning.md`, sections 7 to 9); on the robot the user saw the tabs clear in the unlocked stand.
