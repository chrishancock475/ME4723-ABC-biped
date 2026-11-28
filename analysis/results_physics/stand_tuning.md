# Standing controller tuned for smooth joint motion (simulation, 2026-11-27)

**Result:** a re-tuned gain table, `firmware/biped_walker/gait_tables_asbuilt_smooth.h` (build with `GAIT_TABLES` 2).
In the simulation it settles a push as fast as the table on the robot, swings 20 % less, and passes 2.6 times less
gyro noise into the joints, at the same joint speed. It is **not installed and not yet tried on the robot.**

## What was simulated

The robot as it was on 2026-11-27: 100 mm legs, gait `results_light` (standing pose hips +8.3° / −6.0°), gyro rate
filter 8 Hz + notch 28 Hz, true servos 7 Hz, sideways give at the hips 47° per N·m, gyro noise 0.25°/s (new option
`gyroNoiseDps`), firmware unlock sequence. Each run: 9 s standing, a 0.35 N push for 0.1 s at 5.0 s.
Runner `analysis/run_tune_stand.ps1` (+ `tuneOpts.m`), scores `analysis/score_stand.py`.

| Score | Meaning |
|---|---|
| Swing | largest pitch change after the push |
| Settles in | time until the pitch stays within ±1° of where it ends (4.0 s = not settled) |
| Rocking left | pitch peak to peak over the last 1.5 s |
| Joint speed | fastest real joint motion after the push |
| Noise twitch | rms speed of the corrections while standing still (gyro noise only) |

The two weights that matter most are the LQR's input weight (`lqrInDeg`: larger = more joint effort allowed) and its
contact weight (`lqrArcMM`: larger = the contact point on the sole is held less tightly).

## Sweep A: input weight × contact weight (folders `t1_*`)

| `lqrInDeg` / `lqrArcMM` | Swing | Settles in | Rocking left | Largest correction | Joint speed | Noise twitch |
|---|---|---|---|---|---|---|
| balance off | 7.8° | 4.0 s | 14.7° | 0 | 0 | 0 |
| 0.5 / 5 | 7.2° | 4.0 s | 4.7° | 1.5° | 13°/s | 0.8°/s |
| 0.5 / 10 | 7.1° | 4.0 s | 7.6° | 0.9° | 7°/s | 0.4°/s |
| 0.5 / 20 | 7.1° | 4.0 s | 9.5° | 0.6° | 5°/s | 0.2°/s |
| 1.0 / 5 | 7.0° | 2.5 s | 1.8° | 2.5° | 21°/s | 1.3°/s |
| 1.0 / 10 | 7.0° | 4.0 s | 4.1° | 1.6° | 13°/s | 1.1°/s |
| 1.0 / 20 | 7.2° | 4.0 s | 6.9° | 1.1° | 9°/s | 0.6°/s |
| 1.5 / 5 | 7.2° | 1.9 s | 0.8° | 3.1° | 26°/s | 2.1°/s |
| 1.5 / 10 | 6.8° | 3.0 s | 2.2° | 2.2° | 21°/s | 1.6°/s |
| 1.5 / 20 | 6.8° | 4.0 s | 4.5° | 1.5° | 14°/s | 0.8°/s |
| **2.0 / 5 (on the robot)** | 7.3° | 1.9 s | 0.6° | 3.4° | 30°/s | 3.4°/s |
| 2.0 / 10 | 6.6° | 2.0 s | 1.1° | 2.7° | 27°/s | 1.8°/s |
| 2.0 / 20 | 6.5° | 3.1 s | 2.8° | 2.0° | 20°/s | 0.8°/s |
| 3.0 / 5 | 7.3° | 1.8 s | 0.6° | 3.9° | 32°/s | 6.9°/s |
| 3.0 / 10 | 6.1° | 1.4 s | 0.4° | 4.1° | 40°/s | 3.0°/s |
| **3.0 / 20 (the pick, F2)** | 5.9° | 2.0 s | 1.1° | 3.2° | 32°/s | 1.3°/s |

Reading: raising the contact weight removes most of the noise twitch; raising the input weight buys the response back.

## Sweep B: the other weights around two candidates (folders `t2_*`)

A = 2.0 / 10, B = 3.0 / 20. Defaults: pitch 10°, rate 60°/s, joints 20°.

| Change | Swing | Settles in | Rocking left | Joint speed | Noise twitch |
|---|---|---|---|---|---|
| A, pitch 5 | 5.9° | 1.9 s | 0.6° | 36°/s | 1.6°/s |
| A, pitch 20 | 6.8° | 2.4 s | 1.5° | 25°/s | 2.1°/s |
| A, rate 30 | 5.8° | 1.8 s | 0.6° | 40°/s | 2.5°/s |
| A, rate 120 | 6.9° | 2.4 s | 1.5° | 22°/s | 1.9°/s |
| A, joints 10 / 40 | 6.6° / 6.5° | 2.0 s | 1.2° / 1.1° | 25 / 28°/s | 1.7 / 1.6°/s |
| B, pitch 5 | 4.8° | 1.4 s | 0.4° | 49°/s | 1.5°/s |
| B, pitch 20 | 6.3° | 2.4 s | 1.5° | 26°/s | 0.9°/s |
| B, rate 30 | 4.6° | 1.4 s | 0.3° | 54°/s | 0.8°/s |
| B, rate 120 (F3) | 6.4° | 2.4 s | 1.6° | 24°/s | 0.9°/s |
| B, joints 10 / 40 | 6.0° / 5.9° | 2.4 / 2.0 s | 1.3° / 1.0° | 28 / 34°/s | 1.8 / 1.1°/s |
| 2.5 / 10 | 6.4° | 1.9 s | 0.6° | 34°/s | 2.7°/s |
| 2.5 / 15 (F1) | 6.2° | 2.0 s | 1.2° | 28°/s | 1.3°/s |
| 4.0 / 20 | 5.3° | 1.4 s | 0.3° | 45°/s | 2.1°/s |
| 4.0 / 30 | 5.2° | 1.9 s | 0.7° | 42°/s | 1.2°/s |

The pitch and rate weights move a design along the same line: faster and busier, or slower and calmer.

## Robustness of three finalists and the current table (folders `t3_*`, 44 runs, none falls)

F1 = 2.5 / 15, F2 = 3.0 / 20, F3 = 3.0 / 20 with rate 120.

| Case | Settles in: current / F1 / F2 / F3 | Rocking left | Joint speed | Noise twitch |
|---|---|---|---|---|
| Gain × 0.5 | 2.9 / 4.0 / 4.0 / 4.0 s | 2.1 / 4.4 / 4.2 / 5.0° | 20 / 15 / 16 / 14°/s | 1.5 / 0.9 / 0.6 / 0.7°/s |
| Gain × 1.5 | 1.4 / 1.4 / 1.4 / 1.8 s | 0.4 / 0.3 / 0.3 / 0.5° | 34 / 39 / 45 / 35°/s | 6.9 / 1.8 / 2.3 / 2.2°/s |
| Gain × 2 | 1.3 / 1.3 / 0.9 / 1.3 s | 0.4 / 0.2 / 0.1 / 0.3° | 43 / 54 / 58 / 43°/s | 9.1 / 2.5 / 3.5 / 3.2°/s |
| Servos 4.5 Hz | 1.9 / 2.4 / 2.3 / 2.9 s | 1.1 / 1.3 / 1.2 / 1.7° | 26 / 25 / 28 / 22°/s | 3.6 / 1.1 / 1.3 / 1.3°/s |
| Servos 10 Hz | 1.8 / 2.0 / 2.0 / 2.4 s | 0.5 / 1.2 / 1.1 / 1.6° | 31 / 29 / 32 / 27°/s | 4.2 / 1.2 / 1.3 / 0.8°/s |
| Hips softer (80° per N·m) | 1.9 / 2.0 / 2.0 / 2.4 s | 0.6 / 1.2 / 1.1 / 1.6° | 28 / 30 / 32 / 25°/s | 3.3 / 1.3 / 1.2 / 1.0°/s |
| Hips rigid | 4.0 / 4.0 / 4.0 / 4.0 s | 7.6 / 7.3 / 7.1 / 7.5° | 28 / 28 / 33 / 26°/s | 3.6 / 2.0 / 1.3 / 2.0°/s |
| Floor falling ahead 1° | 1.9 / 2.4 / 2.0 / 2.5 s | 0.7 / 1.5 / 1.4 / 2.0° | 29 / 29 / 33 / 25°/s | 3.6 / 1.8 / 1.9 / 1.7°/s |
| Floor rising ahead 1° | 2.0 / 2.0 / 2.0 / 2.5 s | 1.0 / 1.5 / 1.2 / 1.8° | 31 / 28 / 32 / 26°/s | 3.3 / 1.7 / 1.7 / 1.7°/s |
| Push from the front | 1.9 / 2.5 / 2.1 / 2.5 s | 0.6 / 1.6 / 1.5 / 2.0° | 31 / 29 / 31 / 26°/s | 3.4 / 1.3 / 1.3 / 0.9°/s |
| Harder push, 0.5 N | 2.1 / 2.6 / 2.5 / 3.1 s | 1.3 / 2.2 / 1.9 / 2.9° | 43 / 42 / 46 / 36°/s | 3.4 / 1.3 / 1.3 / 0.9°/s |

Swing after the push: current 7.0 to 8.2° (11.6° for the harder push), F2 5.0 to 6.4° (8.6°).

## The choice: F2 (`lqrInDeg` 3, `lqrArcMM` 20)

| | On the robot (2.0 / 5) | F2 (3.0 / 20) |
|---|---|---|
| Settles a push in | 1.9 s | 2.0 s |
| Swing | 7.3° | 5.9° |
| Rocking left after 4 s | 0.6° | 1.1° |
| Fastest joint speed | 30°/s | 32°/s |
| Noise twitch | 3.4°/s | 1.3°/s |
| Rate gain, left hip / knee | 0.166 / 0.179 s | 0.058 / 0.095 s |
| Slowest closed-loop pole | 4.08 1/s | 2.08 1/s |

- **Why F2:** the same settling time and joint speed as now, less swing, and much less of the gyro's noise in the
  joints (its rate gains are a third to a half of the current ones). It also has room: at `k_scale` 1.5 it is the best
  of all four (1.4 s, 0.3° left) while still twitching less than the current table does at 1.0.
- **If the gentlest motion matters more than settling time:** F3 (rate weight 120): 24°/s, 0.9°/s twitch, 2.4 s.
- **What F2 gives up:** a slightly longer tail (1.1° against 0.6° still rocking after 4 s), and it depends more on the
  gain being right (at `k_scale` 0.5 it does not settle in 4 s; the current table takes 2.9 s).

## Limits of this study

- **Standing only.** No gait walks on these legs in the simulation.
- **The damping comes largely from the hip model.** With rigid hips none of the four settles in 4 s (about 7° still
  rocking); with the measured sideways give they all do. That give is modelled as a spring with a lag, fitted to one
  measurement (7.5° on one foot). How much the real robot damps a push is not known until it is tried
  (tilt-and-release with the balance on).
- The sim has no 27 to 30 Hz mode. The rate filter that deals with it on the robot is in every run, so its lag is counted.
- Joint speeds here are all slow: the servos can do several hundred degrees per second.

## Reproduce

```powershell
cd analysis
$c = [ordered]@{ 'F2' = "'lqrInDeg',3,'lqrArcMM',20"; 'cur' = "'lqrInDeg',2,'lqrArcMM',5" }
& ".\run_tune_stand.ps1" -Cases $c -Prefix t9          # add -Push -0.35 for a push from the front
python score_stand.py t9
```

Export (does not touch the other table files):

```matlab
physics_tipover_sim('export', struct('revC',true,'revCLight',true,'revE',true,'revG',true,'battDrop',70, ...
  'ctrlHz',200,'pwmHz',50,'quantDeg',0.09,'ctrlMode','none','lqrOn',true,'gaitDir','results_light', ...
  'lqrInDeg',3,'lqrArcMM',20,'exportTo','gait_tables_asbuilt_smooth.h','exportStandOnly',true))
```
