# Spec: floor balance and walk validation

| | |
|---|---|
| Doc | SPEC-FBW-001, rev A (draft), 2026-11-26 |
| Applies to | Walker rev J as built on 2026-11-25: chassis 101-J, bracket 102-F (battery 70 mm below the hip), holder 103-C, **printed 100 mm thigh 104-C and shin 105-C (R200 sole), knee servos on the thighs**. Firmware `biped_walker` `dbe0cd1e`, carrier firmware 0.3v. |
| Follows | `docs/SPEC_suspended_motion_validation.md` (SMV). That spec proved the joints move correctly in the air. This one covers what SMV could not: the balance controller and walking on the floor. |
| Goal | Get from "falls in 0.7 s with the balance on" to a repeatable free walk, **without guessing at gains on the robot**: first make the simulation reproduce the real robot, then design the controller in the simulation, then prove it on the floor in small steps. |
| Status | Draft. Items marked **[TBD]** are settled as the phases run. Limits marked *(provisional)* are engineering judgement and are replaced by sim-derived numbers at gate G2. |

## 1. Where we are, and the main finding

Facts from the first floor trials (2026-11-25, notes in `docs/claude_notes/abc-biped-cad-state.md`):

| Fact | Evidence |
|---|---|
| Balance **off**: the robot stands unsupported. | `stand_test.py --k-scale 0` |
| Balance **on**: it falls backward about 0.7 s after the balance fades in, at `k_scale` 0.5, 0.75 and 1.0. | `stand_test.py`, `first_walk.py` |
| The sign chain is correct: IMU pitch, the controller's corrections on all 4 joints, and the physical hip directions. | `sign_test.py`, `tilt_record.py`, the user watching the feet |
| The servos respond at about 7 Hz (the LQR assumes 6 Hz). | 10–90 % rise 54–61 ms on 5° steps |
| The simulation, run the way the gains were designed, stands at every servo speed from 4.5 to 14 Hz. | `analysis/run_stand_balance.ps1`, `results_physics/sb_*` |

**Main finding (2026-11-26, from the code, not yet tested):** the gait and the LQR gains on the robot were designed for a robot that was never built.

- `firmware/biped_walker/gait_tables.h` says in its header: `Design: legScale 0.75`. Every sweep script (`run_stand_balance.ps1`, `run_revG_sweep.ps1`) and the export command in the firmware README use `'legScale',0.75,'kneeAtHip',true,'thighMass',0.013,'shinMass',0.0225`: legs of 75 + 75 mm, a 150 mm sole radius, and the knee servos moved up to the hips.
- The robot has the printed 100 + 100 mm legs, a 200 mm sole radius, and the knee servos on the thighs (`KNEE_SERVO_ON_TORSO 0`).
- The firmware README already says: "On the original 100 + 100 mm legs, the simulation shows the robot falling with any controller." `revC_summary.md` gives the reason: the legs' pendulum strength is 19.9 g·m for the 100 mm legs against 7.1 g·m for the short ones, and the torso's is about 7 g·m (6.8 in the rev G model). The 100 mm cases fell front to back.
- The start pose shows the same mismatch. The hips stand 19.1° apart (+14.5° / −4.6°), which is a 50 mm step on 150 mm legs. On 200 mm legs it is a 67 mm step, and the front foot sits 14.5° along a sole that the project plan says covers 13°.
- The question "which legs is the robot built with?" was asked on 2026-11-18 and never answered (`abc-biped-cad-state.md`, "OPEN QUESTION").

So the 2026-11-25 conclusion "the model, not the gains, is wrong" is right, and this is the most likely way it is wrong. The smaller candidates from that session (straight-leg offset, weight split, knee sag) stay on the list in Phase M, behind this one.

**Update, 2026-11-26 evening (first Phase M and C sims, `analysis/results_physics/asbuilt_100mm_legs.md`):**
- **M6 run, G1 not met.** On the as-built model the installed tables stand at `k_scale` 0.5 and 0.75 and give a growing wobble at 1.0, but no fast backward fall. The leg mismatch weakens the balance; it does not explain the fall by itself. The next lead is the robot's −7.6° lean in the rest pose (the sim says −0.4°), then the knee sag. Both need the robot measured (M1, M4, R1).
- **Standing gains for the real legs:** `lqrInDeg` 2 on `results_light` stands with about a 2× gain margin at servo speeds of 4.5–10 Hz.
- **Walking:** nothing walks on the 100 mm legs with the 1.6 s gaits, with or without the balance, also with lighter legs. This is the "C3 fails" branch of G2.
- **Built the same evening:** the black box (R1), installed over Bluetooth with the tables the robot already had, and a second table set, **not installed**, `firmware/biped_walker/gait_tables_asbuilt.h` holding the C1 choice (build with `GAIT_TABLES` 1). That set is standing only: the firmware refuses `w` and `home` with it. C2 is only partly run (gain and servo speed), so the set has not passed G2.

**What this means for the plan:** re-tuning `k_scale` on the robot can't fix a controller built for different legs. And the simulation may say that the as-built robot can't walk with this gait at all. Gate G2 (§6) is where the team finds that out and decides, before more floor time is spent.

## 2. Phases and gates

Each gate must pass before the next phase starts. Nothing in Phase F runs on gains that have not passed Phase C.

| Phase | What | Robot moves? | Gate at the end |
|---|---|---|---|
| **M** Model match | Measure the robot, set the sim up as built, reproduce the 2026-11-25 fall in the sim. | Only gentle measurements | **G1:** the sim reproduces the three hardware facts (§5, M6). |
| **C** Controller | Design the gait and LQR for the as-built model; robustness tests in the sim; export. | No | **G2:** stands and walks in the sim with margin (§6), or the team picks a design change. |
| **F** Floor | Air regression, held sign check, standing, pushes, supported walk, free walk, safety, endurance. | Yes | **G3:** standing proven (F1–F5). **G4:** walks (F6–F9). |

## 3. Hazards and safety rules

The SMV hazards H1 (foot tabs), H2 (fingers), H5 (battery), H6 (lost link) and H7 (servo heat) apply unchanged. New on the floor:

| # | Hazard | Requirement |
|---|---|---|
| H8 | **Falls.** The robot weighs about 320 g (model value; weighed in M1) and falls from about 250 mm. A fall onto a stalled servo strips gears; onto the Nano's USB side it can break the board. | Test on the floor, never on a bench. Hard, flat walking surface (the gait needs it) inside a ring of soft mats or folded towels starting 150 mm from the feet. Keep `FALL_GOES_LIMP 1` and the fall limits at their defaults (`fall_p` 45, `fall_r` 35) for every free test. |
| H9 | **Catching hands.** A spotter grabbing at a falling robot puts fingers in the leg sweep. | The spotter catches the **chassis top only**. Hovering hands stay ≥ 50 mm away and above the hip line. |
| H10 | **Repeating a failure.** Yesterday the same fall was repeated at three gains with no new information. | **Fall budget:** after any fall, stop, save the data, check the horn screws and foot tabs. A test may be repeated **once** at the same settings. A second fall ends the session for that test until the data explains it. Never change two settings between runs. |
| H11 | **Gains or tables on the robot that the sim has not passed.** | Phase F uses only tables exported at G2. `k_scale` stays between 0 and 1 on the floor. |
| H12 | **Firmware upload erases or bricks.** USB can't be reached with the left leg on. | Install over Bluetooth (OTA, about 6 min, keeps the saved settings; the image must fit: running + packed ≤ 253,440 B). Otherwise lift the Nano out of the carrier for USB. **Ask the user before every install.** Boot-check after each: `i` shows the carrier, the IMU and `ori 1`. |
| H13 | `psave` hangs the Nano (open bug). | Don't use `psave`. Settings that must persist go into `config.h`. `pset` changes are live only and are logged in the run report. |

### 3.1 Roles and stop rules

- **Operator:** runs the scripts and watches the numbers. This can be Claude. **Spotter:** a person at the robot, eyes on the robot.
- **Nothing unlocks until the spotter says "ready"** for that run. The runner beeps before it unlocks (as `sign_test.py` does).
- **E-STOP (`x`) at once** on: a grinding or stall sound, a tab or leg contact, a growing wobble, smoke or a smell, or the spotter saying "stop". The runners send `x` by themselves on tilt past `--max-tilt`, a fall report, battery below 3.4 V, and Ctrl-C.
- **Last resort:** pull the XT30 battery lead.
- Battery ≥ 3.7 V at the start of a session; stop below 3.4 V. Two minutes of rest after any stall or fall (H7).

## 4. Setup and data

### 4.1 Floor and camera

- Hard, flat, level floor (check with a phone level: ≤ 0.5°), friction like the lab bench or tile. Note the surface in the run report.
- Tape a start line and a tick every 100 mm for 600 mm along the walking direction.
- Camera: Logi C270, index 1, **640×480 at 30 fps** (720p gives only 7.7 fps). Side view, lens 100–150 mm above the floor and level, 1.0–1.2 m from the walking line so 600 mm of travel stays in the picture.
- **Facing:** the robot faces image LEFT when its left side faces the camera, and image RIGHT on its right side. Say which in every run (`--forward`). A wrong facing inverted every right-leg sign on 2026-11-25.

### 4.2 Markers

The chassis is free now, so the **two blue torso stickers (T1, T2) are required**: on the chassis side, ≥ 40 mm apart on a vertical line. With them the camera measures the body pitch on its own, the hip gain correction goes away, and the IMU can be checked against the camera. Re-pick with `py -3 track_joints.py pick --camera 1` (five clicks) after any camera or lighting change.

### 4.3 What is recorded

| Stream | How | Rate | Limits |
|---|---|---|---|
| Video | `track_joints.py record` (started by the runners) | 30 fps | about 100 ms camera latency; measure it once with `track_joints.py latency` |
| Status over Bluetooth | `T` lines: state, pitch, roll, battery | 10 Hz | |
| Commanded joints over Bluetooth | `Q` lines after `tq` (it **toggles**: send it only when no `Q` lines arrive) | 10 Hz | arrive about 0.4 s late (up to 1 s); no corrections `du` |
| **Black box (new, §4.4)** | recorded on the robot, sent after the run | 100 Hz | |

Logs go to `pc_controller/tests/logs_cam/` (ignored by Git). Result tables and plots are copied to `pc_controller/tests/fbw_results_<date>/`, which is committed.

### 4.4 Tools to build before the phases that need them

A fall takes 0.7 s. At 10 Hz with a 0.4 s delay, Bluetooth delivers about seven late samples of it and none of the controller's corrections. That is not enough to compare with the sim, so:

| # | Tool | Requirement | Needed by |
|---|---|---|---|
| R1 | **Black box** in the firmware. **Built and installed 2026-11-26 (build `17f76920`, same tables as before); checked on the assembled robot, locked** | A ring buffer in RAM (`Blackbox.h`): at 100 Hz, the robot's `ms`, pitch, pitch rate, roll, the 4 commanded joints, the 4 corrections `du`, the state, the gait clock, the balance fade and the gait phase. 256 samples = 2.56 s, 28 B each. It starts on unlock and freezes 0.5 s after the robot leaves the balancing state (a fall, `x` or `h`). A lock with the robot still balancing does not freeze it, so a later fall is still caught. `bb get` sends it over Bluetooth while the robot is locked (19 s with `bb_fetch.py`); `bb arm` and `bb stop` record by hand (M4). **The next unlock clears it.** PC side: `pc_controller/tests/bb_fetch.py`; `stand_test.py` calls it after every run. The image fits OTA (131.9 KB of 139). On the assembled robot it adds 0.12 ms to the worst control tick (2.65 → 2.77 ms of 5 ms, no overruns). | M4, all of F |
| R2 | **As-built sim set-up** | One named option set for the robot as built (§5, M2), used by every run in this spec, in a sweep script `analysis/run_asbuilt.ps1`. The 100 mm-leg model is already in the sim: `run_stand_sweep.ps1` without `-Short` used it for the rest pose study (`stand_pose.md`), where it stands with the balance off, as the robot does. | M2 |
| R3 | **Controller from another model** in `physics_tipover_sim.m` | An option that takes the gait plan and the gain table from one design (the short-leg export) and runs them on a different plant (as built). This is what the robot did on 2026-11-25. | M6 |
| R4 | **Firmware start sequence** in the sim | Start in the rest pose (±7.5°), glide 1 s to the start pose, fade the balance in over `BALANCE_FADE_S` 0.5 s, with `lqrScale` = `k_scale`. (`standpose` mode already has the glide.) | M6, C |
| R5 | **Disturbance options** in the sim | IMU pitch offset, a zero error per joint, joint sag under load (degrees per N·m), mass and COM changes. | M6, C2 |
| R6 | **Floor runner** `pc_controller/tests/floor_run.py` | One runner for F3–F11, built from `stand_test.py` and `first_walk.py`: spotter beep, gain steps, auto E-STOP, video, black-box download, and a result table (`floor_score.py`) with PASS/FAIL against §7. | F3 |

## 5. Phase M: make the simulation match the robot

| ID | Test | Procedure | Pass / output |
|---|---|---|---|
| M1 | **Build audit** | Check the robot against the sim options, item by item: leg lengths (hip–knee and knee–sole, by ruler), sole radius (STL of 105-C), knee servo position, battery drop, chassis rev. Weigh on a 0.1 g scale: the whole robot; and when it is next apart, each leg assembly (thigh + knee servo + horn hardware, shin + foot) and the battery with its holder. | A filled table: measured against sim value. The whole-robot mass is within 3 % of the as-built model (the short-leg model says 318.2 g), or the model is corrected. |
| M2 | **As-built model** (R2) | Set the sim to `legScale 1`, `kneeAtHip false`, the M1 masses, `revG`, `battDrop 70`, `servoWnTrue 2π·7`, `ctrlHz 200`, `pwmHz 50`, `quantDeg 0.09`. Confirm from the model report that the sole radius is 200 mm and that a leg at `th = TH_CAD` is straight and vertical within 0.5° (this settles the "q = 0 against TH_CAD" candidate by geometry). | Model report saved. Pendulum strengths (torso, legs) recorded. |
| M3 | **Sole reach** | From the 105-C STL: the angle the rocker arc covers each way from the point under the hip. Compare with the stance-leg angles of the gait on the robot (start pose +14.5° / −4.6°). | Arc reach recorded in degrees. If any standing or stance angle is past the arc: recorded as a model fact (the robot rests on a sole end), and the sim's foot contact points are checked to include the sole end. |
| M4 | **Standing pose, balance off** (needs R1 for the IMU trace; camera with blue stickers) | Robot on the floor, side-on. (a) Rest pose: `neutral_offsets.py`. (b) Start pose with no balance: `--k-scale 0`. Five samples each. | Body pitch from the camera, IMU pitch, IMU − camera offset, thigh and shin angles, **knee and hip sag** (measured − commanded). Sim static pose (M2 model, same commanded angles) agrees: body pitch within ±2°. A larger gap is a model error to find before M6. |
| M5 | **Weight on each foot** | One foot on a kitchen scale (1 g), the other on a block of the same height; rest pose and start pose; then swap feet. | Share of the weight per foot. The sim agrees within 10 % of the body weight. |
| M6 | **Reproduce the fall** (R3, R4) | As-built plant, the **installed** gait and gains, the firmware start sequence, `k_scale` 0, 0.5, 0.75, 1.0, 6 s each. | **Gate G1.** The sim shows all three: (1) `k_scale` 0 stands for 6 s; (2) 0.5, 0.75 and 1.0 fall **backward**; (3) the fall is detected (pitch past 45°) 0.4–1.5 s after the fade-in starts. Also compare the first motion with the hardware record: the left hip pulled back and the left knee driven forward to its +15° limit. |
| M7 | **If G1 fails: next candidates, one at a time** (R5) | In this order, each as a single change to the M6 runs, using the M4/M5 numbers: (a) the measured knee and hip sag; (b) the measured IMU − camera pitch offset; (c) the measured weight split (a zero error that puts the weight on one foot); (d) servo dead band and the measured 1.3° hysteresis; (e) floor friction 0.3. | The change that makes the sim meet G1 is kept in the as-built model. If none does: stop, and record a hand-tilt-and-release on the robot with the black box (balance off, then on at `k_scale` 0.25, **held**) to compare frequency and damping with the sim directly. |

**Rule for Phase M:** no gain or gait change on the robot. Its only purpose is a model that fails the way the robot fails.

## 6. Phase C: controller for the as-built robot

All runs use the G1 model. "Stays up" means no fall and tilt inside the sim's own fall limits to the end of the run.

| ID | Test | Procedure | Pass |
|---|---|---|---|
| C1 | **Standing design** | A gait set generated for the 100 mm legs (`biped_rocker_analysis.m`; `results_bz_70` is a short-leg gait and is not used). LQR designed on the as-built model. The **true** servo is set to the measured 7 Hz; the servo speed the design assumes (`servoWn`) and the input weight (`lqrInDeg`) are tuning choices (on the short-leg model a 6 Hz design beat a 7 Hz one). Standing only (`cmd [0 0]`), with the firmware start sequence, 30 s. | Stays up. Pitch within ±3° of its mean after 3 s. No correction at its limit (`LQR_MAX`) or a joint limit for more than 0.2 s. |
| C2 | **Standing robustness** | C1 repeated with one change each: servos at 4.5, 7 and 10 Hz; friction 0.3; IMU offset ±2°; each joint zero ±2°; total mass ±5 %; the M4 sag doubled; a push of 0.1 × body weight for 0.1 s, forward and backward. | All stay up. **Record the worst peak pitch and the recovery time of the push cases: they become the F4/F5 limits.** |
| C3 | **Walking** | The standard sequence `[0 0; 2 1; 10 0; 16 1; 23 0]` over 29 s (stand, walk, stop, stand, walk, stop) and the six robustness tests of `battery_drop_gaits.md` (nominal, friction 0.3, 4.5 Hz servos, 8 Hz servos, 1.5 s and 1.7 s steps). The true servo is at the measured 7 Hz in every test but the two servo-speed ones. | At least 5 of the 6, and the nominal case (7 Hz true servos) must be one of them. The old design failed with 8 Hz true servos, so a pass at 7 Hz with a fail at 8 Hz is a thin margin: say so in the result. Leg–leg, leg–battery and leg–chassis clearance ≥ 3 mm over the whole gait (`'clearance'` mode). |
| C4 | **Export and bench checks** | `physics_tipover_sim('export', …)` with the as-built options; the header must say `legScale 1.00`. Build: the image fits OTA. `test_controller.m` passes in sim mode. The old tables go to `firmware/archive/`. | All true. The README's export command and "written for" section are updated to the as-built design. |

**Gate G2.**
- **C1 and C2 pass, C3 passes:** go to Phase F, all of it.
- **C1 and C2 pass, C3 fails:** Phase F runs F1–F5 (standing) and F6 (supported walk) only. The team chooses a design change for walking. Options already studied in the notes: print 75 mm legs (they exist only in the sim: CAD needed), more torso pendulum (battery lower, limited by the foot-tab clash), a slower gait (2.0–2.4 s per step), or accept a standing and supported-walk demo. **[TBD: team decision, with the C3 numbers in hand.]**
- **C1 fails:** no floor test with the balance on. The robot can still be shown walking in the air and standing with the balance off.

## 7. Phase F: floor tests

Run in order. Each needs the one before it passed in the same session. Every run records video, the Bluetooth log and the black box. F1 is hung in the SMV fixture; F2 is held; the rest are on the floor.

| ID | Test | Procedure | Pass |
|---|---|---|---|
| F0 | **Pre-flight** (every session) | Battery ≥ 3.7 V. `i`: carrier found, IMU OK, `ori 1`, firmware version = the G2 build. `pget k_scale`, `fall_p`, `fall_r`. Camera at 30 fps, five markers found on a still, facing noted. Held in the air: `x` makes the legs limp. On the floor at `k_scale 0`: after `u`, stop the keep-alive and see the robot lock itself within 3.5 s. | All true, written in the run report. |
| F1 | **Air regression with the new tables** | SMV T7 (unlock glide) and T8 (gait, balance off, 3 cycles) on the near leg with `smv_ble.py`. The start pose and the gait are new, so the tab clearance must be seen again. | T7 limits as in SMV. T8: the range of motion matches the new plan within 5°, foot tabs and battery clear by eye and on video, no stall sound. (The Bluetooth timing limits the RMS score; see the SMV report.) |
| F2 | **Sign and size of the corrections, held** | `sign_test.py`, then `tilt_record.py --seconds 20`, robot held in the air at `k_scale 1`. | IMU pitch positive when tipped toes-down. Each joint's slope d(q)/d(pitch) has the sign of the new `gait_tables.h` at the stand phase, and its size is within 30 % of the table value. |
| F3 | **Stand, balance off** | New start pose, `k_scale 0`, unsupported, 30 s. | Stays up. Body pitch (camera) within ±2° of the sim's static pose. IMU − camera within ±2°. This is the baseline for F4. |
| F4 | **Stand, balance on** | Spotter's hands hovering. `k_scale` 0.25, 0.5, 0.75, 1.0, 10 s each, with a lock and a look at the data between steps; then 60 s at 1.0. | At every step: no fall; pitch within ±5° of its mean *(provisional; use the C2 worst case + 2°)*; the swing in the last 5 s is no bigger than in the first 5 s (no growing wobble); no correction at a limit for more than 0.2 s; no servo buzz. The pitch trace at 1.0 matches the sim: same mean within 2°, RMS difference ≤ 2°. |
| F5 | **Disturbance** | At `k_scale 1`: (a) tip the body 5° forward by the chassis top and let go, three times; (b) the same backward; (c) a 30 g mass on a 300 mm string, pulled back 30° and released against the chassis top at hip height, front and back. | Recovers each time. Back within 2° of the mean in the C2 recovery time + 0.5 s *(provisional: 2 s)*, with no more than two swings. No foot slides more than 5 mm (tape ticks). **Gate G3.** |
| F6 | **Supported walk** | A slack string from the chassis top to the spotter's hand, held so it takes load only if the robot tips more than about 20°. `u`, `w`, 3 gait cycles, `s`, `h`, `l`. | The string stays slack (seen on video). Six steps taken, each foot lifts and lands, no tab contact. Pitch within ±15° *(provisional; use the C3 nominal peak + 5°)*. `s` → standing within one step + 0.1 s. |
| F7 | **Free walk** | The same, with no string. Spotter's hands hovering. | No fall. Distance ≥ 70 % of 6 × the planned step. Heading change ≤ 15° over the six steps. Stands for 5 s after the stop. Pitch and roll traces follow the sim's nominal run: peak within 5°. |
| F8 | **Start, stop, start** | The sim's standard sequence on the robot: stand 2 s, walk 8 s, stop, stand 6 s, walk 7 s, stop, stand 6 s. | No fall. Both stops land in the standing pose. Distance within 30 % of the sim. |
| F9 | **Repeatability** | F7 five times in a row, the robot put back on the start line each time, no setting changed. | At least 4 of 5 without a fall or an E-STOP. **Gate G4: the robot walks.** |
| F10 | **Safety on the floor** | (a) During a walk, stop the PC's keep-alive. (b) Held just above a mat with the balance on, tip the robot past 45°. (c) Send `x` during a supported walk. | (a) The walk ends at the next landing and the robot reports "locked: no keep-alive" within 3.5 s end to end. (b) "fall" reported and the servos limp within 0.2 s of passing 45° (black box). (c) Limp within 0.25 s (video). |
| F11 | **Endurance** | 5 minutes of walking in 10-cycle legs with a turn-around by hand between them. Battery read every 20 s. | No fall in at least 8 of 10 legs. Servo cases hold-able for 3 s. Battery ≥ 3.4 V. Horn screws still tight. The step length in the last leg is within 10 % of the first. |

### 7.1 What to do with a failure

| Failure | Do | Don't |
|---|---|---|
| F2 sign or size wrong | Stop. A wiring, direction or export error: fix it at the source and rerun F1–F2. | Don't flip a sign with `pset rev_*` and carry on. |
| F3 pose off by more than 2° | Go back to M4: the model's static pose is wrong. | Don't trim the zeros to match the sim. |
| F4 falls or wobbles | One repeat (H10). Then take the black box into the sim: run the same `k_scale` with the measured start state. If the sim doesn't show it, go back to M7. | Don't sweep `k_scale` looking for a value that works. |
| F6 or F7 falls | Note the gait phase at the fall from the black box. Compare with the sim's weakest phase in C3. | Don't raise `fall_p` to hide it. |

## 8. Pass/fail summary

| Metric | Limit | From |
|---|---|---|
| Sim reproduces the 2026-11-25 fall | all three facts | M6 (G1) |
| Sim static pose against the robot | body pitch ±2°, weight split ±10 % | M4, M5 |
| Sim standing robustness | all C2 cases stay up | C2 |
| Sim walking | nominal + ≥ 5 of 6, including the measured servo speed | C3 (G2) |
| Correction signs and sizes | signs right, sizes ±30 % | F2 |
| Standing, balance on | 60 s, ±5° *(provisional)*, no growing wobble | F4 |
| Push recovery | ≤ 2 s *(provisional)*, ≤ 2 swings | F5 (G3) |
| Free walk | 6 steps, ≥ 70 % distance, ≤ 15° heading | F7 |
| Repeatability | ≥ 4 of 5 | F9 (G4) |
| Keep-alive lock, fall limp, E-STOP | 3.5 s, 0.2 s, 0.25 s | F10 |
| Battery | ≥ 3.4 V under load | all |

## 9. Run report (one per session)

```
FBW run report     date ______  operator ______  spotter ______
Firmware build ______  gait_tables.h design line ______  carrier 0.3v
Battery start ___ V  end ___ V     floor ______  level ___ deg
Camera: side L / R, robot faces image left / right, distance ___ m, latency ___ ms
Phase / test | settings (k_scale, cycles) | result (P/F) | numbers | log, video, black box | notes
Falls (test, time, direction, gait phase, what was checked after):
Settings changed (pset; nothing is saved on the robot):
Firmware installed this session (version, how, who approved):
Gate reached: G1 / G2 / G3 / G4        Next step:
```

Save as `pc_controller/tests/fbw_results_<date>/README.md` with each test's table and plot.

## 10. Open items

- **[TBD]** The team's answer on the legs (§1): keep the 100 mm legs and design for them, or build the short legs. Phase M does not depend on it; G2 does.
- Settled 2026-11-26 (R1): 256 samples, 2.56 s, 18 s download, 0.12 ms added to the worst control tick. Still to do: a recording of the robot balancing.
- **[TBD]** The provisional limits in F4–F7, from C2 and C3.
- **[TBD]** Whether the backup gain table (`USE_LQR_BACKUP`) comes back once the image size is known.
- `psave` hang: not needed for this spec, but every setting stays in `config.h` until it is fixed.
- Carried over from SMV and not blocking: T12 endurance in the air, the left-leg T5 knee phase, the knee range clipped at about −85.5°.

## 11. Quick start (order of work)

```powershell
# Phase M (PC only, after R2-R4 exist)
cd analysis
& ".\run_asbuilt.ps1" -Installed -Scale 0,0.5,0.75,1      # M6: the robot's own tables on the as-built model
# Phase M on the robot (balance off, on the floor, side-on to the camera)
cd ..\pc_controller\tests
py -3 track_joints.py pick --camera 1                       # five clicks: T1 T2 H K F
py -3 neutral_offsets.py                                    # M4a: rest pose
py -3 neutral_offsets.py --k-scale 0                        # M4b: start pose, no balance
# Phase F (after G2, new tables installed with the user's OK)
py -3 sign_test.py                                          # F2, robot held
py -3 stand_test.py --k-scale 0 --seconds 30                # F3
py -3 floor_run.py f4                                       # F4 onward (R6)
```

`run_asbuilt.ps1` and `floor_run.py` do not exist yet (R2, R6). The other scripts are in the repo today.
