# Spec: chassis-tilt fine balance controller, design and testing

| | |
|---|---|
| Doc | SPEC-TBC-001, rev A (draft), 2026-11-30 |
| Applies to | Walker assembly rev K: thighs 104-J, shins 105-J, supports 106-C to 110-C, Nano 33 IoT + Motor Carrier. Firmware `firmware/biped_walker` from the baseline `firmware/master_settings/2026-11-30_first_step` (git tag `baseline-first-step-2026-11-30`) |
| Follows | `docs/SPEC_floor_balance_and_walk_validation.md` (SPEC-FBW-001). That spec's rule stands: no gain is guessed on the robot; it is found in the simulation and then checked on the robot in stages |
| Goal | A controller that takes steps reliably **when conditions are not ideal**: small errors in the servo zeros, joint play, loose hips, a sole that is a polygon and not a circle. It adds a fine balance loop that uses the chassis rotation, on top of the step sequence that worked once |
| Asked for by | The user, 2026-11-30: "make a version of this controller that uses the chassis tilt for fine balance adjustments and responds to the overall balance of the robot with it ... run variation and error in the sims and find controls that are stable with small error in the robot ... take into account in the simulations that the feet are not perfect circles when printed ... for firmware I want you to not shut bluetooth off after a fall ... prioritize stability, but also run batches that prioritize both stability and speed equally" |
| Status | Draft. Simulation phase done 2026-12-01 (results: `analysis/results_physics/tilt_balance_tuning.md`); the items marked **[TBD]** are settled below, each with its date. Robot stages T0 to T7 not started |

## 1. Where we are

Facts from the robot, 2026-11-30 (`docs/claude_notes/abc-biped-cad-state.md`, the trial logs in `pc_controller/tests/logs_cam/`):

| Fact | Evidence |
|---|---|
| One step done and confirmed, once: step, stop inside the loading, 1.5 s balance, 3 s finish move, standing with the right foot ahead | 22:54, baseline folder |
| The same command fell three times in the next ten minutes, each time in a part that had held before (lift, lift, unlock) | 23:02, 23:03, 23:05 |
| The chassis rotation decides the direction of a fall in the finish move: none → backward, full (18°) → forward, half → stands | 22:35, 22:51, 22:54; one trial each |
| Without any rotation the robot falls backward as the lifted leg stretches out | 18:14 and the trials of 2026-11-29 |
| The stance knee's correction swings at 5 Hz: at full gain while standing, at 0.75 on one leg. Half knee gain on one leg stops it | 15:01, 17:38, 18:14 |
| The unlock leans the robot forward 5 to 7° before the trim has acted. A balance fade-in of 0.15 s catches it; 0.5 s does not always | 22:33, 22:46 against 22:47, 22:54 |
| The robot leans 5 to 7° sideways on one leg | every one-leg trial |
| The printed sole is a polygon: straight edges of 8 to 10 mm (10 or 11 corners over the 94 mm arc; the user counts 9 on the part), 0.06 mm proud of the R200 circle at the corners | the user's g-code `105-j printed.gcode.3mf`, layer at z = 10 mm |

What the simulation did and did not predict:

| Predicted | Not predicted |
|---|---|
| A backward fall on loose hips (47°/N·m) without rotation; top-back rotation helps, forward hurts | The 5 Hz knee swing (not with slower servos, dead time or the crude elastic-joint model) |
| A knee zero error shows as a steady standing pitch, and the trim finds it | That the rotation must start in the carry, not in the coming-down |
| Half knee gain still walks | The falls in the loading and their dependence on the rotation |
| | That a smaller planned sag makes the lift fail (the sim fell too, but later) |

**Main finding.** Each failure came from a small steady error in the fore-aft balance that nothing corrected: the planned rotation is a fixed schedule, and the existing balance loop reacts weakly (corrections of 2 to 6° while the robot goes over). The amount of rotation that balances the robot is somewhere between two values that each make it fall, and it will differ from day to day. That calls for a loop that finds it while the robot moves.

## 2. Requirements

| No | Requirement |
|---|---|
| R1 | **Baseline kept.** The first-step build can be put back unchanged (folder and tag above). New behaviour is switched by parameters that default to the baseline's |
| R2 | **Fine balance by chassis rotation.** A loop measures the robot's overall fore-aft balance and turns both hips together (the chassis against the legs) in small, slow corrections on top of the planned rotation |
| R3 | **Stable with small errors.** In the simulation the controller completes the step sequence in every case of the error set of section 5.2, alone and in the listed combinations |
| R4 | **Real sole shape.** The simulation's soles are the printed polygons |
| R5 | **Same sequence in sim and firmware.** The simulation runs the firmware's own sequence: unlock glide and fade, standing trim, walk, stop inside the loading, pause, finish move, rotation schedule with its gate |
| R6 | **Evidence after a fall.** The Bluetooth link stays up through and after a fall; the flight recorder is kept until downloaded |
| R7 | **Two tunings.** A *stable* set (stability first) and a *balanced* set (stability and speed weighted equally), each with its gait, gains and settings, exported as firmware tables |
| R8 | **Safety behaviours unchanged.** Boots locked, refuses motion when locked or uncalibrated, locks after 3 s without keep-alive, a fall locks |

## 3. Controller design

### 3.1 What stays (the baseline)

Gait `K20F51` and its gain-scheduled LQR table; `k_scale`; knee corrections reduced on one leg (`k_knee`); standing trim of the knee zeros (`s_trim`); planned chassis rotation applied at run time (`gait_phi_*.h`, `phi_scale`, `phi_ref`, `phi_out`); stop inside the loading (`stop_ph`); finish move (`f`, `fin_s`, `phi_fin`); mirrored hold.

### 3.2 What is new: the tilt balance loop

- **Signal.** The balance error `e` = the pitch the balance sees minus its reference, and its rate (the filtered gyro rate minus the reference's rate). Both exist in the firmware today (`x[0]`, `x[1]` in `Gait.h`). **Settled 2026-12-01: the pitch error.** The contact position on the standing sole was tried in the simulation and fell in every run; it is dropped.
- **Action.** A rotation offset `dphi` added to the planned rotation: both hips turn by it together. `dphi = -(Kp·e + Kd·de/dt + Ki·∫e dt)`, the sign fixed in the simulation and checked on the robot held in the air.
- **Kept small and slow.** Limit `tb_max` (start: 8°), rate limit `tb_rate` (start: 20°/s), and a low-pass on `e` (start: 0.1 s) so that the loop stays well below the 5 Hz at which the robot's knee has swung. **Settled 2026-12-01:** limit 4°, rate 20°/s, low-pass 0.1 s, `Kp` 0.75, `Kd` 0.0375 s, **no integral part** (every integral gain tried fell; the standing knee trim keeps the job of finding the day's steady error). Gains of 1.25 and above fall in the simulation, so 0.75 has little room upward: do not raise it on the robot without a simulation run.
- **Reference.** The LQR's pitch reference does not follow `dphi` (the legs take it); `phi_ref` stays for the planned part. Settled 2026-12-01: kept so (the reference does not follow `dphi`).
- **Where it acts.** Standing, on one leg, in the pause and in the finish move. Its integral is kept across phases and cleared at the unlock.
- **Parameters** (run time): `tb_kp`, `tb_kd`, `tb_max`, `tb_rate` (no `tb_ki`: the integral part was dropped). `tb_kp` 0 by default: baseline behaviour.

### 3.3 Smaller changes that go with it

| Change | Why |
|---|---|
| Balance on (at a reduced gain) during the glide from the rest pose; fade-in 0.15 s by default | The forward lean at the unlock builds while the balance is off |
| The knee trim starts from the last value found, not from 0 | The start pose is forward-heavy until the trim has acted |
| `finish` and the pause in the firmware's own sequencer ("step" command: walk, stop at `stop_ph`, pause `pause_s`, finish), so that the timing does not depend on the PC link | Two falls came from the PC script's timing |
| Bluetooth kept up after a fall (R6) | Three falls left no recording |

## 4. Simulation model changes (before any tuning)

| No | Change | Check |
|---|---|---|
| M1 | Faceted soles: the contact points stay on the shin mesh's 10 mm facets instead of being moved onto the R200 circle (`soleFacets`) | Standing run: the robot settles on a facet; contact position moves in steps |
| M2 | Firmware sequence in the sim's clock: `stop_ph`, finish move, and a step sequencer (stand, walk, stop, pause, finish, repeat) | The sim's clock lands on the same gait times as the Python copy of the firmware clock (2026-11-30) |
| M3 | Rotation applied at run time with the firmware's schedule and gate (`phi_scale`, `phi_ref`, `phi_out`, `phi_fin`) | With the planner's baked rotation switched off, same hip angles as the firmware build at five gait times |
| M4 | Knee gain on one leg only; fade-in time; trim only in the standing pose | Code review against `Gait.h` / `biped_walker.ino` |
| M5 | The tilt balance loop of 3.2 | Sign test: a push forward gives a correction that brings the robot back |

**Model validation gate (V1).** With loose hips (47°/N·m), 2° joint play and faceted soles, the sim is run through the robot's three finish-move trials (`phi_fin` 0, 0.5, 1). It should fall backward, stand, and fall forward. If it does not, that is written down as a limit of the model, and results from the sim are treated as *comparisons between controllers*, not as predictions for the robot.

## 5. Tuning and test plan in the simulation

**Outcome of gate V1 (2026-12-01): failed.** With hips at 30°/N·m the simulation stands for `phi_fin` 0, 0.5 and 1 alike; with hips at 47 it falls before the finish move. It does not reproduce the robot's backward / stand / forward bracket. So every result of this section is a *comparison between controllers on the same set of errors*, not a prediction of what the robot will do.

**As run:** the trials were two steps (right, then left), not four, to keep a batch under two hours.

### 5.1 The task

One *trial* = unlock from the rest pose, stand 4 s (trim), then **four steps** in the step-pause-finish sequence, then stand 3 s. A trial *passes* when the robot is upright at the end (|pitch| and |roll| under 10° in the last second, no body on the floor) and has moved forward at least 60 % of four steps.

### 5.2 Error set

| Kind | Values |
|---|---|
| Knee zero error, both knees | −3, −2, +2, +3° |
| Hip zero error, both hips | −3, +3° |
| Uneven zero errors | (−2, −3, +1, −2)°, (+2, +3, −1, −2)° |
| Joint play | 0, 2, 3° |
| Hip sideways give | 12, 30, 47°/N·m |
| IMU pitch offset | −1, +1° |
| Weight | 15 g added 20 mm ahead of / behind the hip axis (battery position, wiring) |
| Soles | faceted (always on after M1); one run with the circle for comparison |
| Servo speed | 6, 7, 8 Hz |
| Start | rest pose leaning −2, +2° |

Stage A runs each error alone on the nominal robot (play 2°, hips 30). Stage B runs **30** random combinations drawn from the set (a fixed random seed, the same draws for every controller).

### 5.3 Scores

- **Stability score** = share of trials passed; ties broken by the worst margin of the standing contact to its tab end, then by the largest tilt.
- **Speed** = forward distance per second over the four steps, pauses included.
- **Stable tuning** maximises the stability score; speed is reported, not optimised.
- **Balanced tuning** maximises `0.5 × stability score + 0.5 × (speed / fastest passing speed)`, with a floor: no candidate below **80 %** of the stable tuning's stability score.

### 5.4 What is varied

| Group | Parameters |
|---|---|
| Tilt balance loop | `tb_kp`, `tb_kd`, `tb_ki`, limits, signal choice |
| Existing balance | `k_scale`, `k_knee`, the LQR table's weights |
| Sequence | `stop_ph`, pause, `fin_s`, `phi_fin`, rotation amount and timing |
| Gait (balanced tuning) | phase times (a faster lift, carry, coming-down), pause length down to 0, step length |

Order: the tilt loop first with everything else at the baseline (does it make the baseline robust?), then the sequence, then the gait for speed.

### 5.5 Result (2026-12-01)

| | Stable | Balanced |
|---|---|---|
| Firmware set | 11 (`K20F51`) | 13 (`K20F51x80`, every phase at 0.8 of its time) |
| Tilt loop | `tb_kp` 0.75, `tb_kd` 0.0375, `tb_max` 4, `tb_rate` 20 | the same |
| Sequence | `stop_ph` 3.1, pause 1.5 s, `fin_s` 3 | `stop_ph` 2.48, no pause, `fin_s` 1.5 |
| 30 random error combinations completed (baseline without the loop: 17) | 25 | 27 |
| Speed | 4.6 mm/s | 7.1 mm/s |

Continuous walking (no stop at each step) fell in 12 of 16 runs and is not part of either tuning. On the robot the stable tuning goes first (T4 to T6): its gait and timing are the ones that worked once.

## 6. Firmware

| No | Item |
|---|---|
| F1 | Tilt balance loop and its parameters (3.2), off by default |
| F2 | Items of 3.3 |
| F3 | Bluetooth after a fall (R6): cause found first, from the code and the logs of the three lost links |
| F4 | Size: the build is 140,036 bytes; the limit for Bluetooth updates is checked and, if it is real, space is made (the unused table sets are already compiled out) |
| | **State 2026-12-01:** F1 and F3 are in the code and build (141,316 bytes), not installed. F2 is open except the Bluetooth item. F4 is open: the build is over the size for Bluetooth updates, USB only. F5: sets 11 and 13 |
| F5 | Each exported tuning is a table set with its own number and a comment in `tables.h` saying what the simulation showed and what has not been tried |

## 7. Tests on the robot

Stages, each only after the one before has passed. Every trial: level surface, rest pitch within 2.5°, a hand ready, the user's word on what happened before a result counts (telemetry cannot see a hand).

| Stage | Test | Pass |
|---|---|---|
| T0 | Robot check: horn screws, supports, tabs clear, battery seated; straight positions in the app | done and noted |
| T1 | Baseline standing trial, then the baseline step, three times | at least two of three complete: the robot is back in the state of 22:54. If not, T0 again |
| T2 | Held in the air: tilt loop on; tilt the chassis by hand forward and back | hips turn the way the sim says, smoothly, no swing |
| T3 | Standing with the tilt loop, 20 s; a light push forward and back | returns to within 2°, no growing swing |
| T4 | One step with the stable tuning, five times | five of five |
| T5 | Two steps (right, then left), five times | four of five |
| T6 | Four steps | three of five |
| T7 | The balanced tuning: T4 to T6 again | as above |

A fall at any stage: download the recorder, read it before the next trial, and do not change two things at once.

## 8. Deliverables

- Simulation and planner changes; batch scripts for the trials of section 5; a results file `analysis/results_physics/tilt_balance_tuning.md` with the tables and what was learned.
- Firmware with F1 to F5; table sets for the stable and the balanced tuning.
- This spec updated with the numbers marked [TBD] and the outcome of gate V1.

## 9. Open items

- Why the same command fell three times after it worked: the robot's state (T0) or the controller's margin. T1 separates the two.
- The simulation does not reproduce the rotation's effect on the direction of the fall (V1 failed, 2026-12-01). Only the robot can set `phi_fin`.
- The errors the tilt loop does not cover are all the same kind: the weight too far back at the lift (hips turned 1° or more top-back together with weight behind, knees 3° back, play 3°). Every control change that rescued them lost a forward case. The tab is too short to cover both; shins 105-K / 111-A (tab 8 mm toward the heel) are the hardware answer, built and not printed.
- The 5 Hz knee swing has no model. The tilt loop is kept slow to stay clear of it; that is a design rule here, not a tested margin.
- The foot tabs touch when the joints have play (leg-contact check); unchanged by this work.
- Shins with the tab moved toward the heel (105-K, 111-A) are built but not printed; in the sim they widen the margin where most falls start.
