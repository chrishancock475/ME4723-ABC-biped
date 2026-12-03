# Tilt balance loop: tuning in the simulation (2026-12-01)

Results for `docs/SPEC_tilt_balance_controller.md`. Everything here is simulation. Nothing in this file has been tried on the robot.

## Read this first

- **The simulation does not predict this robot.** Gate V1 of the spec failed: the sim does not reproduce the robot's three finish-move trials (`phi_fin` 0 fell backward, 0.5 stood, 1 fell forward). With hips at 30°/N·m the sim stands for all three; at 47 it falls before the finish move. The sim also has no 5 Hz knee swing. So the numbers below compare controllers on the same set of errors. They are not a forecast of how often the robot will stand.
- A trial here is **two steps** (right, then left) in the firmware's sequence: unlock, stand 4 s with the knee trim, walk, stop inside the loading, pause, finish move, stand. The spec asked for four; two keeps a batch under two hours.
- Model: rev K masses, 100 mm legs, soles as the printed polygon (`soleFacets`), 2° joint play and hips at 30°/N·m unless the case says otherwise.
- Score a batch with `python analysis/score_seq.py <prefix>`. PASS = both steps made and upright at the end.

## The two tunings

| | Stable | Balanced (stability and speed) |
|---|---|---|
| Gait | `K20F51` (3.48 s per step), firmware set 11 | `K20F51x80` (every phase at 0.8 of its time, 2.78 s per step), firmware set 13 |
| Tilt loop | `tb_kp` 0.75, `tb_kd` 0.0375, `tb_max` 4, `tb_rate` 20 | the same |
| Stop | `stop_ph` 3.1 | `stop_ph` 2.48 |
| Pause at the landing | 1.5 s | none |
| Finish move | `fin_s` 3 | `fin_s` 1.5 |
| Stand between steps | 1 s | 0.3 s |
| Everything else | as the baseline of 2026-11-30 (`k_scale` 0.75, `k_knee` 0.5, `fade` 0.15, `s_trim` 0.6, `phi_fin` 0.5, `phi_out` 4) | the same |
| 30 random error combinations completed | 25 | 27 |
| Speed over the two steps, standing start to standing end | 4.6 mm/s | 7.1 mm/s |
| Balanced score (0.5 × share completed + 0.5 × speed / fastest) | 0.74 | 0.95 |

In the sim the balanced tuning is ahead on both counts. **For the robot the stable tuning still goes first**: its gait and timing are the ones that worked once on 2026-11-30, and the fast gait asks the knee for 434°/s, close to what these servos can do (the runs limited the servo to 450°/s; the real limit under load has not been measured).

## 1. Does the tilt loop help? One error at a time (batch `ea1`)

19 cases, baseline sequence.

| Tilt loop | Completed (of 19) |
|---|---|
| off (the baseline) | 11 |
| `kp` 0.5 | 14 |
| `kp` 0.75 | 15 |

| Case | off | 0.5 | 0.75 |
|---|---|---|---|
| nominal | pass | pass | pass |
| knees −3° | back | back | back |
| knees −2° | back | pass | pass |
| knees +2°, +3° | pass | pass | pass |
| hips −3° | pass | pass | pass |
| hips +3° | back | back | back |
| uneven zeros A | pass | back | pass |
| uneven zeros B | forward at the unlock | same | same |
| play 0° | pass | pass | pass |
| play 3° | back | back | back |
| hips 12°/N·m | pass | pass | pass |
| hips 47°/N·m | back | pass | pass |
| IMU −1° | pass | pass | pass |
| IMU +1° | back | pass | pass |
| 15 g ahead | pass | pass | pass |
| 15 g behind | back | pass | pass |
| servo 6 Hz, 8 Hz | pass | pass | pass |

"back" = fell backward at the first lift (7.1 to 7.5 s).

Found on the way (earlier batches of the same night):
- Signal: the pitch error works. The contact position on the standing sole as the signal fell; dropped.
- Sign: a forward error turns the thighs forward (chassis top back).
- Gains 0.5 to 1.0 complete on hips 30 and 47; 1.25 and 2.5 and above fall.
- An integral part fell at every value tried; dropped. The standing knee trim does that job.

## 2. Changes aimed at the cases that still fail (batch `ea2`)

Nine cases, tilt loop 0.75.

| Change | Completed (of 9) | Note |
|---|---|---|
| none | 5 | reference |
| rotation in from mid-lift | 3 | loses two it had |
| rotation 24° | 5 | same cases |
| stronger, longer standing trim | 5 | same cases |
| planned lean 26 mm | 4 | rescues knees −3°, loses knees +3° and play 0 |
| mid-lift rotation + stronger trim | 5 | rescues knees −3°, loses knees +3° |

Every change that rescues a backward case loses a forward one. The foot tab (42 mm) is too short to cover errors in both directions. Shins 105-K / 111-A (tab 8 mm toward the heel) are the hardware answer: built, not printed, not simulated in this sequence.

## 3. Random combinations of errors (batch `eb1`)

30 draws, seed 20261201, the same draws for every controller (`analysis/run_seq_stageB.ps1` lists them). Each draw: four zero errors within ±2°, play 1 to 2.5°, hips 12 / 30 / 47, IMU ±1°, 15 g within ±20 mm, servo 6 to 8 Hz.

| Controller | Completed (of 30) |
|---|---|
| baseline, tilt loop off | 17 |
| tilt loop 0.75 (the stable tuning) | 25 |

The five the stable tuning does not complete (c06, c13, c15, c21, c29) all fall backward at the first lift, and all have both hips turned 0.7 to 1.7° the same way with the added weight behind the hip axis. The loop loses no draw that the baseline completes.

## 4. Speed (batches `es1`, `eb2`)

Tilt loop 0.75, true servo limited to 450°/s.

Eight error cases (`es1`):

| Sequence | Completed | Speed |
|---|---|---|
| stable (pause 1.5 s, finish 3 s) | 7 of 7 (the nominal run crashed in MATLAB; the same case passed in `ea1`) | 4.5 mm/s |
| pause 0.5 s, finish 2 s | 8 of 8 | 5.6 |
| no pause, finish 1.5 s | 8 of 8 | 6.4 |
| fast gait, pause 0.5 s, finish 2 s | 8 of 8 | 5.8 |
| fast gait, no pause, finish 1.5 s | 8 of 8 | 7.1 |
| continuous walking (no stop), 6 s | 1 of 8 | |
| fast gait, continuous walking | 3 of 8 | |

Continuous walking is not ready: the stop-and-finish at every step is what holds the result. A gait at 0.65 of the time needs the knee at 534°/s and was left out.

The 30 random draws of section 3 (`eb2`):

| Sequence | Completed | Mean speed |
|---|---|---|
| stable (from `eb1`) | 25 of 30 | 4.6 mm/s |
| no pause, finish 1.5 s, gait `K20F51` | 24 of 29 (one run crashed) | 6.6 |
| no pause, finish 1.5 s, gait `K20F51x80` | 27 of 30 | 7.1 |

The fast gait's three failures (c13, c21, c27) fall backward at the second step (12 s), not the first.

## 5. What is not covered

- The cases with the weight too far back at the lift (section 2).
- The forward fall at the unlock with uneven zeros B: the loop does not act before the balance has faded in.
- The 5 Hz knee swing: no model. The loop is kept slow (0.1 s filter, 20°/s) to stay away from it; that is a rule, not a tested margin.
- The leg-contact check: **failed, every run** (section 7).
- More than two steps.

## 6. Firmware (built, not installed)

- `Gait.h`: the tilt loop, same order and sign as the sim; parameters `tb_kp`, `tb_kd`, `tb_max`, `tb_rate`, off by default.
- `biped_walker.ino`: Bluetooth advertises again after a disconnect, and the robot reports `ev fall` (pitch, roll, rate, gait time, mode, uptime) and `ev up` with the reset cause.
- Sets 11 and 13 build to 141,316 bytes each: over the size for Bluetooth updates, so USB only.
- Not done from the spec's section 3.3: balance during the glide at the unlock, the trim starting from its last value, the step sequence inside the firmware (the PC script still times it).

## 7. Leg-contact check (2026-12-01, `check_leg_contact.py <run> --model model_revK`)

Run on all 60 runs of the two tunings (`eb1_k075_*`, `eb2_x80s2_*`). **Every run fails.** None of these runs counts as a walk.

| | Stable (30 runs) | Balanced (30 runs) |
|---|---|---|
| Runs with the legs closer than 3 mm at some time | 30 | 30 |
| Runs with the tabs through each other while both feet are loaded | 30 (median 76 % of that time, up to 88 cells) | 30 (median 81 %, up to 105 cells) |
| Runs with the tabs through each other while one foot is in the air | 16 | 17 |

It is always shin/foot against shin/foot: the two foot tabs. Thighs never touch.

**On two feet it is the geometry, not the errors.** Each tab is 41 mm long and reaches 19 mm past the midline, so the two tabs share the same strip of floor and can only sit one behind the other. Positions along the walking direction in the nominal run, joints rigid in the check:

| Pose | Left tab | Right tab | Between them |
|---|---|---|---|
| Rest (locked) | +4..+45 mm | −46..−5 mm | 9 mm clear |
| Standing after the unlock | −9..+32 | −49..−8 | 1 mm overlap: end to end |
| Standing after step 1 (right foot ahead) | −58..−17 | −23..+18 | 6 mm overlap |
| Standing after step 2 (left foot ahead) | −22..+19 | −57..−16 | 6 mm overlap |

The feet stand about 35 to 40 mm apart along the walking direction and the tabs are 41 mm long. The sim lets them pass through each other; on the robot the rear tab's front edge would meet the front tab's rear edge and the servos would push against it. Not checked on the robot.

**With one foot in the air it depends on the hips' sideways give.** All 12 draws with stiff hips (12°/N·m) are clear in the swing; the draws with 30 and 47°/N·m are not (up to 88 % of the swing, 34 cells): the leaning standing leg brings its tab under the passing one.

What would clear it (none tried): a longer step or a standing pose with the feet further apart; tabs shortened where they face each other; stiffer hips (support legs 108-D pull that way). Shins 105-K / 111-A move both tabs the same way, so they do not change this.

## 8. Re-plan for tab clearance (2026-12-01): a longer step does not solve it

**Where the gap goes.** The plan itself is clear: on two feet the tabs are 8.7 mm apart (K20F51, rigid, chassis level; the same check run on the planned angles). The simulated robot loses it in two ways:

| Run (nominal errors) | Standing after the unlock | Standing after a step |
|---|---|---|
| no joint play | 8.6 mm clear | 2.1 mm |
| 2° joint play | 0.3 mm, tabs into each other | tabs into each other (6 mm) |

- 2° of play lets the hips and knees settle so that the feet stand about 8 mm closer along the walking direction.
- The stand after a step keeps half of the chassis rotation (`phi_fin` 0.5) and the robot does not lean back by all of it; that costs about 6 mm more.

**Longer steps** (`analysis/replan_from.m`: K20F51's options with `D` changed). In the plan the tabs move apart (58 mm: about 16 mm; 64 mm: about 22 mm), but the weight starts the lift further behind the rear end of the standing tab: 1.6 mm (51), 5.6 (55), 8.2 (58), 12.0 (64).

| Batch | Step | Completed (of 8 error cases) | Completed with the legs clear |
|---|---|---|---|
| `er1`, tab as built | 58 mm | 0 | 0 |
| `er1`, tab as built | 64 mm | 0 | 0 |
| `er2`, tab 8 mm toward the heel (105-K / 111-A) | 55 mm | 3 | 0 |
| `er2`, same | 58 mm | 1 | 0 |
| `er2`, same | 64 mm | 0 | 0 |

For comparison, K20F51 with the tab as built completes 8 of 8 of these cases, none with the legs clear. With the tab as built the longer steps fall backward at the lift; with the heel-shifted tab they mostly fall forward, and the four runs that complete still have the tabs into each other.

**So:** on these feet the step cannot be made long enough to keep the tabs apart and still balance. The tab has to be about as long as the step for the balance, and the two tabs share one strip of floor.

**Not known:** whether the robot's joints really settle the way the sim's 2° of play does. If they do, the tabs meet end to end on the robot whenever it stands, and the play itself takes up the first millimetres without force. Looking at the tabs while the robot stands unlocked would settle it.

**Robot, 2026-12-01 (the user looked): standing unlocked, the foot tabs are clear of each other.** How far apart was not measured. The sim with 2° of joint play has them into each other in that pose (0.3 mm, 23 shared cells); with no play it has them 8.6 mm clear. So in this pose the sim's joint play closes the feet more than the robot's joints do, and the two-feet overlap reported in section 7 is at least partly the model, not the robot. Still open: the stand after a step (the sim loses about 6 mm there even with no play) and the swing with loose hips; neither has been looked at on the robot.

## 9. The robot with hip supports 108-D (2026-12-01 evening)

**Robot.** The user fitted supports 108-D (screw holes moved 2 mm, so the hips sag less) and re-zeroed the left leg in the app (`SERVO_ZERO_US` {1282, 1467, 1198, 1467}). Build `dea0b000` (set 11, tilt loop off) installed over USB.
- 17:09 standing only: stood on its own (user), pitch −0.4°, trim 0.86°.
- 17:28 the baseline step of 2026-11-30: **fell forward in mid step** (user), at gait time 2.41 s, the end of the coming-down. It leaned 3 to 5° onto the standing leg (7 to 10° in the good trial) and its pitch stayed near 0 where the good trial went back 10 to 14°. Bluetooth stayed up: the fall event and the recorder arrived.

**Sim, batch `es2`** (`analysis/run_seq_stiff.ps1`): hips 12°/N·m, 1° joint play, baseline sequence, five cases (nominal, knees −2°, knees +3°, hips −3°, 15 g behind).

| Gait | Planned drop of the lifted side | Tilt loop off | Tilt loop 0.75 | Completed with the legs clear |
|---|---|---|---|---|
| `K20F51` (set 11) | 15 mm | 5 of 5 | 5 of 5 | 0 |
| `K20F51s07` (set 14) | 7 mm | 0 of 5 | 0 of 5 | 0 |
| `K20F51s05` (set 15) | 5 mm | 0 of 5 | 0 of 5 | 0 |

- Every run of the two smaller-drop gaits falls forward at 7.5 to 7.8 s, in the first step. With a smaller drop the plan has the weight further forward when the landing foot is still in the air (stance contact at first touch +8.7 mm for 7 mm, −2.5 mm for 15 mm).
- So the sim does not support planning a smaller drop for the stiffer hips. Sets 14 and 15 build (141,308 bytes) and are **not recommended**; not installed.
- The sim does not reproduce the robot's fall either: its 15 mm gait completes on stiff hips, the robot's fell.
- Leg contact on the completed runs: tabs into each other 3 to 39 % of the run (about 75 % on the loose model with 2° play). Still not clear.

**Robot, 19:26 and 19:29: the tilt loop turns the right way and is UNSTABLE on the floor.** Held in the air (balance off, gain 1.5, limit 12°): chassis 20° back, both thighs 12° back, smooth (recorder and user). Standing on the floor with the trial values (gain 0.75, rate term 0.0375, limit 4°, balance at 0.75): a forward-back sway with a period of about 2.8 s from the first second (+5°, −5°, +30°, −7°, +39°, ...) and a forward fall. The same robot stood quietly two hours earlier with the loop off. Every sim model passed this gain. **The stable and balanced tunings of this file both include this loop, so neither is a tuning for the robot.** The loop is off by default in the firmware and must stay off until it has been reworked.

## 10. More margin at the lift (2026-12-01 evening, batch `el1`)

**Robot first.** The baseline step on the 108-D robot, same command: 17:28 fell forward in mid step; 19:35 completed (user: on its own; saved in `firmware/master_settings/2026-12-01_step_with_108D/`); 19:41 tipped back over the heel at the lift (user). Pitch when the foot lifts: about +2° in the completed step, −5° in the heel fall. A second step tried by accident at 19:37 fell at its lift.

**Lever.** `toeM`: how far before the rear foot's toe end the rock stops. Gait K20F51 has 5 mm and starts the lift with the weight 1.6 mm behind the rear end of the standing tab. With 1 mm the weight is 1.5 mm inside it, and the landing is unchanged (first touch: stance contact −2.5 mm in both). A shorter step also gains margin (49 mm + toeM 1: 3.8 mm; 47 mm: 2.8 mm) but lands 2 to 4 mm further back and brings the tabs closer in the plan (5.3 / 3.5 mm in the swing against 7.3).

**Sim** (`analysis/run_seq_lift.ps1`: hips 30, 2° play, tilt loop off, baseline sequence, nine cases; reference `ea1_off_*`):

| Case | K20F51 (set 11) | Lt1 (toeM 1) | Lt1i15 (and lean in 2× faster) | L49t1 | L47 |
|---|---|---|---|---|---|
| nominal | pass | pass | pass | pass | pass |
| knees −2° | back | pass | pass | pass | pass |
| knees −3° | back | pass | pass | pass | pass |
| knees +3° | pass | forward at the unlock | forward at the unlock | forward at the unlock | forward at 6.8 s |
| hips −3° | pass | pass | pass | pass | pass |
| hips +3° | back | back | back | back | back |
| hips 47°/N·m | back | pass | pass | back | pass |
| IMU +1° | back | pass | pass | pass | pass |
| 15 g behind | back | pass | pass | pass | pass |
| **Completed (of 9)** | **3** | **7** | **7** | **6** | **7** |
| Completed with the legs clear | 0 | 0 | 0 | 0 | 0 |

- `Lt1` rescues five of the six backward cases without the tilt loop and keeps the landing. It loses knees +3° (forward at the unlock, 2.1 s: its standing pose sits further forward).
- Leg contact: every completed run has the tabs into each other 78 to 93 % of the run on this model (2° play). On the robot the user saw the tabs clear in the unlocked stand; the stand after a step and the swing are not checked.
- `Lt1` is exported as firmware set 16 (`gait_tables_walk_Lt1.h` + `gait_phi_Lt1R18.h`), build 141,308 bytes, not installed. Trial values: `stop_ph` 3.12, `--stand-ph 0.343910`.

**Robot, 21:00 to 21:11: neither new gait fixes the lift.** Set 16 (`Lt1`, toeM 1 mm) stood, then fell forward at the lift. Set 17 (`Lt3`, toeM 3 mm, not simulated) stood, then fell back at the lift and was caught (user). First-step trials on the 108-D robot that day, pitch at 0.8 / 1.1 / 1.4 s after the walk command:

| Gait | Time | 0.8 s | 1.1 s | 1.4 s | Outcome |
|---|---|---|---|---|---|
| set 11 (toeM 5) | 17:28 | −3° | −2° | −2° | forward in mid step |
| set 11 | 19:35 | −2° | 0° | +2° | completed |
| set 11 | 19:41 | −3° | −3° | −7° | back over the heel |
| set 16 (toeM 1) | 21:01 | −2° | +5° | +18° | forward at the lift |
| set 17 (toeM 3) | 21:11 | −3° | −2° | −7° | back at the lift |

Every trial is 2 to 3° back at the end of the rock and splits one way or the other in the next half second, while the lifting foot unloads. The sim rated `Lt1` at 7 of 9 against 3 of 9 for set 11; the robot does not show that. One completed step in five.

## 11. Where the robot trials ended (2026-12-01, 21:38) and what they say

The user stopped the trials: "go back to the drawing board on this".

**The lift is a balance point about 0.3° wide.** Set 17, forward lean set through the balance's pitch reference (`p_trim`, script `--trim-walk`):

| Standing pitch just before the step | At the lift |
|---|---|
| 0° (no lean) | back |
| +0.9° | back |
| +1.1° | through |
| +1.2° | through |
| +1.4° | forward |
| +1.9° | forward |

On either side the pitch runs away within about 0.3 s of the foot unloading and the balance correction reaches its 25° limit without catching it. Twelve first-step lifts were tried that day; three went through; one whole step ended standing (19:35, set 11).

**Not tools for this:** `toeM` (5 / 3 / 1 mm: back, back, forward, one or two trials each); `hip_back` (turns the chassis about the hips, moves little weight); the tilt balance loop (unstable on the floor at the sim's gain).

**Found on the way:** the knee corrections are halved by gait phase from the lift to the END of the loading (`Gait.h` line 202), so the pause at the landing and the first part of the finish move run at half knee strength with both feet down. Script option `--knee-land 1` restores them at the landing; not tested (no trial reached the landing after it was added).

**Reading (not proven).** At lift-off the standing foot's contact is planned at the rear end of its tab. The feet land a tab length apart so that the two tabs stay off each other, and with that spacing the weight cannot get further onto the front foot before the rear foot is on its toe end. On the end of the tab the sole cannot roll backward: backward, the robot is an inverted pendulum with a time constant of about 0.13 s. That fits the 0.3 s run-away and the user's "tipped back over the heel". The forward run-away is not explained by it.

## 12. One-leg balance: the shake measured and a fix that works in the hand (2026-12-01, 22:10 to 22:26)

User: "find a way to stabalize the robot when it is balancing on one leg so that it can stabalize itself in real time when the leg is lifted".

- **Sim, one-leg hold** (`run_one_leg_hold.ps1`, `score_hold.py`, batch `oh1`): 20 of 22 held, with the robot's present gains too, and no 3 to 8 Hz swing. The sim shows neither the knife edge nor the shake: it cannot design this.
- **Robot: the one-leg balance is weak or it shakes.** Knee correction on one leg at 0.375 of the design (`k_scale` 0.75 × `k_knee` 0.5): no shake, the lift only goes through from a start pitch within about 0.3°. At 0.75 of the design (`k_knee` 1): the standing knee shakes.
- **The shake, recorded** (one-leg hold at `stop_ph` 1.7, robot held, `--hold-lock`; `first_walk_20261201_221540_bb.csv`; tool `pc_controller/tests/shake_from_recorder.py`): 5.45 Hz, growing; standing-knee correction 14.6° peak to peak, standing hip 5.5°, gyro rate 123°/s, pitch 3.4°. At 5.45 Hz the knee correction is 4.5° per degree of pitch at −168° to it, and the rate leads the pitch by 86°: the 8 Hz low-pass delays the rate term by about 60° there, so it adds to the pitch term instead of damping.
- **Fix tried in the hand:** gyro-rate notch moved from 28 Hz to 5.45 Hz, Q 2 (`notch_f`, `notch_q`, run time). Same held hold (`first_walk_20261201_221849_bb.csv`): knee correction 3.4° peak to peak, hip 1.4°, rate 34°/s, pitch 1.6°; strongest line 2.0 Hz, amplitude 0.58 against 5.38; not growing.
- **Not shown:** a hands-off hold. Three attempts (22:20 not started, 22:24 and 22:26) never reached the lift: the robot fell forward at the unlock, the second time with the notch back at 28 Hz, so that is not the notch. The two-foot stand at the unlock had worked all day until about 21:30; the rest pitch had crept forward over about 25 falls. The robot needs inspecting and re-zeroing before anything else.
- **For the firmware (not done):** a second rate notch for the one-leg part of the step, keeping the 28 Hz one; halve the knee corrections only while one foot carries the robot (today: lift to end of loading); arm the recorder on a start from the right-foot-forward hold.

**Robot, 22:40 and 22:43: first hands-off hold on one leg.** The user asked whether the angle comes from the accelerometer or the integrated gyro (it is a complementary filter, accelerometer time constant 1 s) and had `acc_tau` set to 5 s.
- 22:40, `acc_tau` 5, strong knee, notch for the step, lean 1.15°: the stand was quiet hands-off for 17 s; the backward dip of 1 to 3° that every earlier trial showed by 0.8 s after the walk command was gone; the lift went forward (the lean was now too much).
- 22:43, the same with **no lean**: standing pitch 0.0 ± 0.1°, lift through, then about **6 s on one leg hands-off** (video: no hand on the robot from 0.8 to 6.5 s after the walk command), pitch −1 to −5°, roll −3 to −5°, no growing swing. The finish move from the hold then fell backward in the loading and was caught.
- Settings: `k_scale` 0.75, `k_knee` 1, `acc_tau` 5, rate notch 5.45 Hz / Q 2 from just before the walk command (`--notch-walk`), `stop_ph` 1.7, set 17. One trial; the three changes are not separated.

## 13. Which tab position to print (2026-12-02, overnight)

**Where the contact sits on the sole.** `s = −200 mm × (hip q + knee q − pitch)` in radians, + toward the toe (the R 200 sole arc is centred on the hip of the straight leg; against the sim's own contact column the formula is within 1 to 5 mm). The pitch enters with a minus: a backward lean puts the contact toward the heel. Tab as built: −22.9 to +18.7 mm.

| Robot recording (2026-12-01) | Contact of the standing foot |
|---|---|
| standing, front foot | −22 to −25 (the tab's rear end) |
| heel falls at the lift, 19:41 and 21:14 | −32 to −43, from 0.8 s on |
| forward fall at the lift, lean 2°, 21:20 | −14 to −19 |
| held hold at pitch 0 (lean 1.15°), 22:18 | +2 to +8 |
| hands-off holds 22:43, 22:48 | −4 to −8 at pitch −3°, then −16 to −38 as it drifted back and fell |

These use the commanded joint angles: ±7 mm for 2° of joint play. The sim's hold sits at +6 to +14 mm for the same pitch: the robot stands 10 to 20 mm further toward the heel than the sim.

**Sim, batch `ts1`** (`analysis/run_tab_shift.ps1`; gait `Lt3`, `k_scale` 0.75, knee corrections full on one leg, no lean, hips 30, 1° play):

| Tab moved toward the heel | Two steps, completed of 8 | One-leg hold 6 s, held of 4 |
|---|---|---|
| 0 mm | 5 | 4 |
| 4 mm | 6 | 3 |
| 6 mm | 6 | 1 |
| 8 mm | 6 | 0 |
| 12 mm | 5 | 0 |

The hold falls in the sim are forward, within about 1 s on one leg: the sim's contact is past the moved tab's front end. Leg contact: every completed step run still has the tabs into each other on this model (25 to 34 % of the run).

**Choice: 4 mm (105-L left, 111-B right).** It centres the tab (−26.9 to +14.7) on where the robot held hands-off, gains 4 mm at the end the robot fell off, and is the most the sim's hold accepts. 8 mm (105-K / 111-A) fits the robot's present sit-back posture better and is the second choice; it leaves 3 mm at the front if the robot is brought to the planned posture.

A longer tab is not available: the two tabs share the strip under the midline and the step is 51 mm.

**Sim with the robot's sit-back posture, batch `tl1`** (`analysis/run_tab_shift_lean.ps1`, 2026-12-02; the same as `ts1` with the IMU offset set so the sim leans back 2°, 3° or 5°):

| Tab moved toward the heel | Two steps (lean 2° / 3° / 5°) | One-leg hold (lean 2° / 3° / 5°) | Pitch range in the hold at 5° |
|---|---|---|---|
| 0 mm | done / done / **fell backward at 7.2 s** | held / held / **fell at 7.3 s** | −33.6 to −9.4° |
| 4 mm | done / done / done (pitch to 25.9°, 68 % of the time off the tab) | held / held / held | −17.7 to −2.7° |
| 8 mm | done / done / done (pitch to 19.9°, 30 % off the tab) | held / held / held | −10.8 to −3.3° |

The as-built tab falls backward at 5° of sit-back, the way the robot did. Both moved tabs survive it; 8 mm is calmer at 5°. With `ts1` (no lean: 4 mm holds 3 of 4, 8 mm 0 of 4), **4 mm is the only position that passes in both postures, so the choice stands**; 8 mm is the one to print next if the robot still sits back 5° with 4 mm fitted. Leg contact: all eight completed step runs have the tabs through each other on this model (24 to 38 % of the run), so none counts as a walk. One MATLAB process hung at exit after writing its results and held the batch open until 09:13; its run (`tl1_hd_s00_imu5`) is complete.

## 14. A flat patch in the curved sole (2026-12-02, batch `fp1`)

Asked: does the present controller work on a sole with a flat patch? Sim option `flatMM` / `flatAtMM` (a chord cut into the R 200 sole and tab: 20 mm is 0.25 mm deep, 30 mm is 0.56 mm). `analysis/run_flat_patch.ps1`; settings as `tl1`; lean = IMU offset 3° (the robot's sit-back).

| Sole | Two steps, upright / lean 3° | One-leg hold, upright / lean 3° | Roll shake 3 to 8 Hz in the hold [° p-p] |
|---|---|---|---|
| curved, tab as built (`ts1`, `tl1`) | done / done | held / held | 1.7 |
| curved, tab 4 mm to heel = 105-L (`tl1`) | done / done | held / held | 0.6 to 1.0 (with lean) |
| flat 20 mm under the hip | done / done | held / held | 1.8 / 1.9 |
| flat 20 mm, 6 mm to heel | done / done | held / held | 2.7 / 1.8 |
| flat 30 mm under the hip | done / **fell backward 16.8 s** | held / held | 3.1 / 2.3 |
| flat 30 mm, 6 mm to heel | done / **fell backward 7.5 s** | held / **fell 7.5 s** | 2.7 / - |
| flat 30 mm, 6 mm to heel, tab 4 mm to heel | done / done | held / held (pitch to -15.9°) | 2.9 / 1.7 |

The controller is not upset by a 20 mm patch, and gains nothing from it. A 30 mm patch is worse: it falls backward with the sit-back lean where the curved sole does not, and the roll shake in the hold is up to twice as large. Leg contact: all eight completed step runs have the tabs through each other (31 to 52 % of the run). **No flat patch; 105-L / 111-B stay the parts to print.**
