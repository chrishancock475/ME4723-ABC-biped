# Team ABC biped: guide for Claude

This repo is the ME 4723 capstone project of Team ABC. It is a 4-DOF educational biped (hip and knee pitch on each leg) built on the Arduino Engineering Kit Rev 2:
- **Boards:** a Nano 33 IoT plugged into a Nano Motor Carrier.
- **Servos:** four micro servos on the carrier's SERVO1–4 headers.
- **Power:** an 18650 cell hung under the chassis.
- **Control:** a MATLAB app on the PC drives it over Bluetooth LE.

Teammates use this file to ask Claude what parts of the project do, why they are the way they are, and how to change them safely. Read the docs named below before answering. Most design decisions have a recorded reason.

## Where the context is

| Need | Read |
|---|---|
| Design state, decisions and gotchas (the long-running notes) | `docs/claude_notes/abc-biped-cad-state.md` (the main one), `part-numbering-rule.md`, `cn-design-analysis.md` |
| Why something was done, in the words of the person who asked | `docs/chat_history/*.md`: the full build chats, as user messages, Claude's replies and one-line tool notes. Search them with grep: they are long. |
| Project plan and requirements | `analysis/PROJECT_PLAN.html` (Rev B) |
| Controller, simulation and tuning results | `analysis/results_physics/asbuilt_100mm_legs.md` (the robot as built: what the recorder found, 2026-11-26/27) , `stand_tuning.md` (standing gains tuned for smooth joints) and `walk_tuning.md` (walking in the sim, 2026-11-27: the balanced-gait generator `analysis/make_balanced_gait.m`; gait `S13` walks in the sim, **but the sim lets the legs pass through each other and in that walk they do** (section 9; check every walking run with `analysis/check_leg_contact.py`); firmware set `GAIT_TABLES` 3 is exported and must not be run on the robot); older: `battery_drop_gaits.md`, `revC_summary.md`, `revE_tuning_status.md`, `pid_final/PID_README.md` |
| The servo shake (a servo hunting by itself): evidence, likely cause, ranked fixes, test plan | `docs/claude_notes/servo-shake-research.md` (2026-11-29), with the measurements in `analysis/results_physics/asbuilt_100mm_legs.md` section 21 (read its corrections block) |
| Master copy of this robot's settings (zeros, the installed program and its source, the walk settings, the app sequences) and the readings to check it against | `firmware/master_settings/2026-12-05_master_working_walk/README.md` (the working walk, 2026-12-05; the earlier master, standing only, is `2026-11-29/`) |
| Parts, numbers and revs | `analysis/cad/PART_REGISTER.md` |
| Firmware | `firmware/biped_walker/README.md` (main), `firmware/biped_walker_pid/README.md`, `firmware/TESTS_README.md` |
| PC app | `pc_controller/README.md`, `SPEC.md`, `TEAMMATE_GUIDE.md` (user guide) |
| Safety test of the motion, robot hung in the air, webcam | `docs/SPEC_suspended_motion_validation.md` (draft; run before any floor walk) |
| Balance and walking tests on the floor: match the sim to the robot, design the controller, then staged floor tests | `docs/SPEC_floor_balance_and_walk_validation.md` (draft, 2026-11-26; read §1 first: the installed gait and gains are for the sim-only 75 mm legs) |
| Full hardware assembly, rest pose | `analysis/cad/PART_REGISTER.md` (hardware table and quantities), `analysis/results_physics/stand_pose.md` |

The notes in `docs/claude_notes` were written as they happened. A dated line can be superseded by a later one, so the latest date wins. Check claims against the code before relying on them.

## Folder map

- **`analysis/`:** MATLAB design and simulation.
  - `biped_rocker_analysis.m`: gait, inverse kinematics, ZMP, torque and servo sizing.
  - `physics_tipover_sim.m`: the 3D rigid-body sim of the real robot. It holds the LQR/PID controllers, the gait clock and the robustness tests, and its `'export'` mode writes `firmware/.../gait_tables.h`.
  - `physics_6dof_sim.m` / `physics_8dof_sim.m`: the hip-roll and ankle-roll studies.
  - `make_batt_gaits.m`: gaits for each battery drop.
  - `pid_design.m`, `voxel_fea.m`, `bracket_strength.m`: PID design, voxel FEA and bracket strength.
  - `run_*_sweep.ps1`: parallel batch runs.
  - `results_*`: gait sets.
  - `results_physics/`: sim runs. Their animation GIFs are in Git LFS.
- **`analysis/cad/`:** SolidWorks automation.
  - Every part rev is built by a PowerShell script (`build_*.ps1`) through the SolidWorks API, using the helpers `SwTools.cs` and `SwBuild.cs`.
  - The outputs are in `new_parts/`; each script writes a `*_log.txt`.
  - Current assembly: `new_parts/walker assy revJ.SLDASM`, with every screw and nut (rev G has no fasteners).
- **`STL for printing/`:** print files named `<part no>-<rev> ...`. Old revs are in `superseded/`.
- **`firmware/`:**
  - `biped_walker/`: the main Nano 33 IoT sketch. It runs the LQR balance, the gait clock, BLE remote, parameters, OTA updates and the carrier servo backend.
  - `biped_walker_pid/`: a PID variant. It is not usable on rev G.
  - `carrier_d11/`: custom firmware 0.3v for the Motor Carrier's SAMD11 co-processor (1 µs servo pulses, synced 50 Hz frames), with its build and flash scripts.
  - `test_imu/`, `test_bluetooth/`: board checks.
- **`pc_controller/`:** the MATLAB app (`biped_controller`, or `biped_controller('sim')` with no hardware). `+biped/` is the package; `tests/` holds the sim and hardware tests.
- **`designs/CN/`:** analysis of teammate Chijindum's alternative design.
- **`vendor CAD/`, `ABC_biped_revE_SolidWorks/`:** Arduino board models and an older rev E CAD bundle.

## Rules the team follows

- **Part numbers:** every printed part has a number and rev engraved on it ("101 J"). A new rev bumps the letter, re-engraves the label and adds a row to `PART_REGISTER.md`. Numbers are never reused. Hardware is numbered 201+ and is not engraved.
- **CAD:** don't edit the team's original CAD. Make copies and build new revs with a script, so they can be rebuilt. Run SolidWorks hidden through the API, and check every scripted cut by its volume change or its face box.
- **Firmware:** the robot boots LOCKED. It refuses motion until it is unlocked, and refuses Unlock until the IMU orientation is calibrated (`o`). It also locks itself after 3 s without a PC keep-alive. Keep these safety behaviours.
- **Servo zeros from the app:** the app's Servo zeros tab writes `pc_controller/zeros_for_firmware.txt` (the `SERVO_ZERO_US` line, with the date and the change per joint). When asked to "upload the firmware with the zeros from the app": read that file, put its line into `firmware/biped_walker/config.h` (keep the old values in the comment, with the date), build, and ask before installing (USB, with the Nano out of the carrier).
- **Floor:** run the robot on a hard, flat floor only. It does not work on a carpet (2026-12-05): the stand sits tilted and it falls over sideways at the first step.
- **Simulations:** the sim lets the legs pass through each other. Every simulated run judged a success gets the interference check (`python analysis/check_leg_contact.py <run> --model model_revK`; `analysis/score_seq.py` runs it on its PASS runs) before it is reported or exported. Without it the result is "not checked", not a pass.
- **Settings:** a USB upload (`bossac -e`) erases the parameters saved on the robot. Bluetooth (OTA) updates keep them. The firmware must stay under ~139 KB for OTA; it is 132.8 KB now (2026-11-27, built without the backup gain table).

## Current state (2026-11-23)

- **Hardware:** chassis 101-J, bracket 102-F (70 mm battery drop), holder 103-C, thigh 104-C, shin 105-C, with M2 horn, tab and carrier screws and nuts.
- **Controller:** gain-scheduled LQR, input weight 3.75, plus a backup 4.0 table (`k_set`). It passes 5 of 6 sim robustness tests and fails only with 8 Hz servos. The PID walker does not walk on rev G.
- **Bluetooth:** tested 2026-11-23, 18/19 checks pass. Only the first connection misses its spec (20 s against 10 s).
- **Not yet done:**
  - walking on the real robot;
  - IMU orientation calibration on the assembled robot;

## Running things

- **MATLAB:** R2024a, with no extra toolboxes needed for the app. Run sims as `matlab -sd analysis -batch "physics_tipover_sim('startstop', struct(...))"`; the sweep scripts show working option sets.
- **Firmware:** `arduino-cli compile --fqbn arduino:samd:nano_33_iot firmware/biped_walker`, then `upload -p <COM port>`. The carrier firmware needs the custom core described in `firmware/carrier_d11/build.sh`.
- **App:** in MATLAB, `cd pc_controller; biped_controller`.
- **Paths:** scripts were written on one Windows PC, so some hold absolute paths (`C:\Users\drago\Documents\...`) and the SolidWorks install path. Adjust them to your clone.
