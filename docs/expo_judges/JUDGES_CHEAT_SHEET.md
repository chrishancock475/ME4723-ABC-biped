# Judges' cheat sheet: Team ABC biped (G02)

**Team Autonomous Biped Controls | Inverted Pendulum Based Balancing Bipedal Robot.** Written 2026-12-06.
Full wording and the demo order: `JUDGES_SCRIPT.md`. **[CONFIRM]** = check before the day.

## One sentence each

| | |
|---|---|
| **What it is** | A 4-joint walking, self-balancing biped built on the Arduino Engineering Kit with 3D-printed parts |
| **Problem** | Legged balance is taught on paper or on research robots (about $14,000 **[CONFIRM]**); a kit-sized biped has no joint to lean sideways, so it tips |
| **Our answer** | A curved sole that rolls like a wheel, a tab under each foot to stand on, and a model-based balance controller |
| **How well** | Stands, rights itself, balances on one foot, walks four steps hands-off repeatedly (six at best). Slow, and fussy about floor and calibration |

## Numbers to know

| Robot | |
|---|---|
| Height / mass | about 215 mm / about 0.47 kg (model) |
| Joints | 4: hip and knee pitch on each leg. No ankle, no hip roll |
| Leg | thigh 100 mm + shin 100 mm |
| Sole | arc, radius 200 mm, centred at the hip |
| Foot tab | reaches about 20 mm past the midline |
| Balance point on one foot | 31 mm outside the foot (flat foot) → 15 mm inside (with tab) |
| Battery | one 18650 cell, 70 mm below the hips |
| Boards | Arduino Nano 33 IoT + Nano Motor Carrier |
| Control rate | tilt read 200 times/s, servo pulses 50 times/s |
| Link | Bluetooth LE; MATLAB app on a laptop, Python app on Windows and Android |

| Performance | |
|---|---|
| Self-righting, motors off | comes back from about 10° (9° and 11.6° yes, 15° no) |
| One-leg balance | 4 to 5 s, hands off |
| Steps in one run | 4 of 4, eight times; best 6 |
| Steps in a row over attempts | 24 (six four-step runs, 6 Dec) |
| Speed | about 11 s per step; best four steps in 57.9 s (one run) |
| Planned step | 48 mm, 3.48 s (rock 0.71, lift 0.78, carry 0.54, down 0.48, load 0.97) |
| Knee shake | 5 to 7 Hz on one leg; knee swing 8–13° → 2.7° with the predictor (one test) |
| Bluetooth test | 18 of 19 checks pass |
| Parts cost | about $152 used, $169 out of pocket; kit $289 list |

## The three ideas, in order

1. **Rocker sole.** Leg 100 + 100 mm, sole radius 200 mm: a straight leg rolls like a wheel centred on the hip. The hip stays level and standing needs almost no torque.
2. **Inward tab.** Puts the support under the body's midline, so the robot can stand on one foot with no sideways joint.
3. **Control.** Gain-scheduled LQR (64 points along the step) balances it as an inverted pendulum. An internal-model (Smith-type) predictor removes the motion the controller causes itself. A contact hold puts the weight back on the tab before every step.

## Names to use

| Say | Not |
|---|---|
| Gain-scheduled LQR | "AI", "PID" |
| Internal model control / Smith-type predictor | Model predictive control |
| Quasi-static rolling-contact gait | Cycloidal gait |
| Four steps hands-off, six at best | "It walks continuously" |

## Limits, said plainly

- Pauses and re-balances after every step.
- Hard, flat, level floor only. Fails on carpet; a 1.75° slope made it fall.
- Servo zeros must be right within about 1°; re-zero after a leg is taken apart.
- "Walk several body lengths" is **not met**: best run about 0.29 m, a little over one body height.

## Safety (judges like this)

Boots locked · will not move until unlocked and calibrated · locks after 3 s without the PC · locks on a fall.

## Demo checklist

- [ ] Hard, level spot: tilt reading agrees within 0.5° when the robot is turned 180°
- [ ] Battery above 4.0 V
- [ ] App connected, tilt chart showing; phone or laptop charged
- [ ] One stand test and one four-step walk done before the judges come
- [ ] Clip open: `first_walk_20261206_094759.mp4` (four steps, 57.9 s)
- [ ] Spare shin in hand for the foot explanation

**If it falls:** "That is the margin we mentioned." Play the clip. One retry at most.

## Still to confirm

- [ ] Research-humanoid price quoted (ROBOTIS OP3)
- [ ] Mass on a scale
- [ ] One timed 30 s stand
- [ ] Who did what, one line per teammate
- [ ] The robot walks again after today's reassembly (as of 6 Dec 17:06 it stands but falls in step 1)
