# One-leg hold, hands-off, 2026-12-01 22:43 and 22:48

The firmware, command and recordings of the two runs in which the robot (hip supports 108-D) lifted its right foot and held itself on the left leg for 4 to 5 s with no hand on it. Not a baseline for walking: the hold tips backward after a few seconds and bringing the foot down from it is untested. The videos stay on the PC (`pc_controller/tests/logs_cam/`, not in git).

**Do not edit these files.**

| File | What it is |
|---|---|
| `biped_walker_e7dc0ba7.bin` | The installed program (141,308 bytes, CRC32 `e7dc0ba7`), built with `-DGAIT_TABLES=17` (gait `Lt3`) from the `config.h` of this commit. USB only |
| `first_walk_20261201_224317_*` | Run 1: serial log, recorder, and a strip of 12 video frames (no hand on the robot from 0.8 to 6.5 s after the walk command) |
| `first_walk_20261201_224844_*` | Run 2: serial log and recorder |
| `first_walk_20261201_221540_bb.csv` | The 5.45 Hz shake recorded in a held hold (knee at 0.75 of design, notch at 28 Hz) |
| `first_walk_20261201_221849_bb.csv` | The same held hold with the rate notch at 5.45 Hz: shake gone |
| `first_walk_20261201_212001_strip.jpg` | Frames of a forward fall at the lift (2° lean), for comparison |

## The command

Switch the robot off and on first (see below), set it at rest, hands off.

```
py -3 pc_controller/tests/first_walk.py --upright-deg 2.5 --stand-ph 0.331293 --k-scale 0.75 --pset fade=0.15 --pset k_knee=1 --pset s_trim=0.6 --pset tb_kp=0 --pset acc_tau=5 --pset notch_q=2 --notch-walk 5.45 --pset phi_scale=1 --pset stop_ph=1.7 --pset phi_out=4 --pset phi_fin=0.5 --auto-trim 8 --walk-s 1.0 --pause-s 4 --end-s 4 --cycle-s 6.96 --max-tilt 45
```

- `acc_tau=5`: accelerometer time constant of the angle filter, 5 s instead of 1 s (the user's question). With 1 s every trial read 1 to 3° back by the end of the rock; with 5 s it does not.
- `k_knee=1`: knee corrections on one leg at full table strength (0.75 of the design with `k_scale` 0.75). At 0.5 the lift only went through from a start pitch within about 0.3°.
- `--notch-walk 5.45`, `notch_q=2`: gyro-rate notch moved onto the 5.45 Hz shake just before the walk command, back to 28 Hz at the end.
- `stop_ph=1.7`, `--pause-s 4`: the gait clock stops in mid carry and the robot holds there 4 s; then the finish move.
- No forward lean (`--trim-walk`).

## What the two runs showed

| | 22:43 | 22:48 |
|---|---|---|
| Standing before the step | 0.0° ± 0.1° | 0.0° ± 0.1° |
| Lift | through | through |
| On one leg, hands-off | about 5 s, pitch −1 to −5°, roll −3 to −5° | about 4 s, pitch −1 to −7°, roll −8° |
| End | backward in the finish move, caught | backward out of the hold about 1 s before the finish move, caught |

## Known faults in this firmware

- The chassis-rotation gate is not cleared at a lock: after a run that fell in the finish move the next unlock stands with both thighs about 4.6° back and falls forward. **One power cycle per run** (the script refuses when the robot has been on for more than 100 s).
- The flight recorder returns the previous run after a start from the right-foot-forward hold.
- The knee corrections are scaled by `k_knee` from the lift to the end of the loading, not only while one foot carries the robot.
- The tilt balance loop (`tb_kp`) is unstable on the floor: leave it at 0.

Full account: `docs/claude_notes/abc-biped-cad-state.md` (2026-12-01) and `analysis/results_physics/tilt_balance_tuning.md`, sections 9 to 12.
