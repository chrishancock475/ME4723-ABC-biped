# Baseline: the first step, 2026-11-30 22:54

The firmware, settings and command with which the robot took one step on its own and finished standing with the right foot forward. **It worked once.** Three repeats of the identical command in the next ten minutes fell (see "What it does not show"). Keep it as the reference to go back to under good conditions, not as a walking controller.

**Do not edit these files.** A later baseline gets its own dated folder. Git tag: `baseline-first-step-2026-11-30`.

## What is here

| File | What it is |
|---|---|
| `biped_walker_accceb1d.bin` | The installed program (140,036 bytes, CRC32 `accceb1d`), built with `-DGAIT_TABLES=11`. At this size it is over the roughly 139 KB noted for Bluetooth updates: install it over USB |
| `config.h` | The `firmware/biped_walker/config.h` it was built from |
| `zeros_for_firmware.txt` | The servo zeros as the app's Servo zeros tab wrote them at 14:57 |
| `first_walk_20261130_225452_serial.log` | Everything sent to and received from the robot in the trial (Bluetooth) |
| `first_walk_20261130_225452_bb.csv`, `_bb.json` | The robot's flight recorder: the last 2.55 s before the lock (standing after the step) |
| `trial_console_output.txt` | What the trial script printed |

There is no video: the script's camera did not open that evening (`camera 1 did not open`), for any trial.

## The robot

| Item | State |
|---|---|
| Parts | Assembly rev K: thighs 104-J, shins 105-J (tab as designed), hip bodies 106-C / 107-C, knee bodies 109-C / 110-C, support legs 108 (the user had made 108-D that day, screw holes moved 2 mm; which legs were fitted is not recorded) |
| Firmware | `ver biped_walker 140036 accceb1d Nov 30 2026 22:44:07`, `tables bal_K20F51 legScale 1.00 lqr 6.00 arc 30` |
| Servo zeros `SERVO_ZERO_US` | `{1348, 1665, 1198, 1467}` µs (set in the app at 14:57 that day) |
| IMU axes, gyro scale, wiring, directions, rest pose | as in `../2026-11-29/README.md` (unchanged in `config.h`) |
| Battery | 3.86 V standing, 3.79 V lowest in the trial |
| Floor | the user's level surface (two earlier falls that evening were on a surface that was not level) |

## The gait and the controller

- **Gait `K20F51`** (`analysis/make_balanced_gait.m`): 51 mm step, 3.48 s per step, the weight carried 20 mm forward on the standing foot through the lift and carry, the unloaded side planned 15 mm low. Chassis planned level.
- **Chassis rotation, applied by the firmware** (`gait_phi_K20F51R18.h`, `Gait.h`): 18° top-back, in over the carry, held through the coming-down and the loading. On top of the level plan, both hips turn by it.
- **Balance:** gain-scheduled LQR, table gains input 6 / contact 30, used at `k_scale` 0.75. Knee corrections at half strength while one foot carries the robot (`k_knee` 0.5), full on two feet.
- **Unlock:** balance fades in over 0.15 s (`fade`). The knee zeros are trimmed while it stands (`s_trim` 0.6), 8 s.
- **Landing:** a stop sent 1 s after the walk command lands inside the loading (`stop_ph` 3.1 s of gait time). The robot balances there 1.5 s.
- **Finish:** command `f`: one 3 s move to the standing pose with the landed foot ahead, the rotation going slowly to half (`phi_fin` 0.5, `phi_out` 4 s). Then 4 s standing, then lock; the hold keeps the right foot ahead.

## The command

```
py -3 pc_controller/tests/first_walk.py --no-video --k-scale 0.75 --pset fade=0.15 --pset k_knee=0.5 --pset s_trim=0.6 --pset phi_scale=1 --pset stop_ph=3.1 --pset phi_out=4 --pset phi_fin=0.5 --auto-trim 8 --walk-s 1.0 --pause-s 1.5 --end-s 4 --cycle-s 6.96 --max-tilt 45
```

The script waits until the robot has stood within 2.5° of upright and still for 3 s, beeps three times, then unlocks.

## What the trial showed

| Phase | Reading |
|---|---|
| Standing, trim | pitch to 0, trim found (0.2 to 1.9° in the trials of that evening) |
| On one leg | pitch within −13.8°..+3° (the planned lean back is 18°), roll about −6° |
| Pause at the landing | pitch −7.7°, roll −5.5° |
| Finish move | pitch −8, −12, −7, −4°; roll −5.7 → −1.5° (the weight goes onto the new front foot) |
| Standing, right foot ahead, 4 s | pitch −1.8..+3.0°, roll −1°, largest correction 1.9° |
| Lock | locked, pitch +2.8, +0.5, −1.1°, legs stay where they are, no fall event |

The user watched it and confirmed it stood on its own.

## What it does not show

- **Not reproduced.** The same command at 23:02 and 23:03 fell at the lift, and at 23:05 fell forward at the unlock. Battery and settings were the same. The rest pose read 3.2 to 3.5° forward before those repeats (under 1.5° in the afternoon), so the robot had probably shifted after the day's 20 falls; that was not checked.
- **One step, not walking.** The second step (left leg, from the right-foot-forward stance) has not been tried.
- **`phi_fin` is bracketed by one trial each:** 0 fell backward, 1 fell forward, 0.5 stood.
- The simulation does not reproduce this sequence (stop, pause, finish) and did not predict several of the failures on the way; see `docs/claude_notes/abc-biped-cad-state.md`, 2026-11-30.

## To go back to it

1. Check the robot first: horn screws, supports, foot tabs clear of each other, battery seated; the straight positions in the app's Servo zeros tab.
2. Install `biped_walker_accceb1d.bin` over USB (Nano out of the carrier), or check out the tag and build with `-DGAIT_TABLES=11`.
3. Level surface. Run a standing-only trial first (`--stand-max 0` in place of the walk options), then the command above.
