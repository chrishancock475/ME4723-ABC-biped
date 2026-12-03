# Biped balance and stepping: curriculum

A teaching module built around the Team ABC biped: a 4-servo, rocker-foot robot on the Arduino Engineering Kit Rev 2 (Nano 33 IoT on a Nano Motor Carrier), driven from a MATLAB app over Bluetooth. Draft of 2026-12-03, written from the project's own records.

**Status of this draft.** The lessons, exercises and numbers are checked against the project's files and the MATLAB functions in `matlab/` run as printed. The lessons have **not been taught or timed with students**; the durations are estimates. Items the team must decide are marked **TEAM**.

## What students should be able to do at the end

1. Explain why a robot on two point-like feet falls, and estimate how fast, with the linear inverted pendulum model.
2. Work out where a curved foot touches the floor from the joint angles and the body's tilt, and say whether that point is on the foot's support tab.
3. Solve the forward and inverse kinematics of a two-link leg.
4. Explain how a tilt estimate is made from a gyro and an accelerometer, and predict the error a gyro offset causes.
5. Describe what a balance controller does with tilt and tilt rate, and why a filter in the loop can cause or cure a shake.
6. Explain the trade a gait designer makes between step length and stability margin on this robot, with numbers.
7. Plan and run a hardware test safely, change one thing at a time, and report a result honestly, including what a simulation can and cannot show.

## Who it is for and what they need first

- **Audience:** second- or third-year engineering students, or anyone who has finished the kit's earlier modules. **TEAM: confirm the audience and the module number** (the site page calls it Module 7).
- **Before starting:** servo control with the Motor Carrier, reading an IMU, basic trigonometry, and enough MATLAB to edit and run a function.
- **Not needed:** control theory. Lesson 6 introduces state feedback from scratch; the gain calculation itself uses `lqr` from the Control System Toolbox and is shown, not required.

## What the robot can and cannot do (3 December 2026)

Students should hear this on day one. The module is honest about an unfinished machine, and that is part of what it teaches.

| The robot | Status |
|---|---|
| Stands with the balance on | Reliable when it starts within about 2.5° of upright |
| Balances on one leg, hands off | About 7 s, several times; not every try |
| Takes one step and stays standing | Once in five tries with one setting (2 December) |
| Walks | **No** |
| Simulation | Compares designs; it does **not** predict this robot well, and it lets the legs pass through each other |

Every hardware lab below uses only what is reliable: standing, tilting by hand, moving joints with the robot held or hung. The one-leg and stepping work is offered as an open challenge (Lesson 9), not as a lab that must succeed.

## Lessons

| # | Lesson | Time (estimate) | Needs the robot? | File |
|---|---|---|---|---|
| 1 | Why standing is controlled falling | 50 min | No | [01](01_controlled_falling.md) |
| 2 | The curved foot and where it touches | 50 min | No | [02](02_curved_foot.md) |
| 3 | Leg kinematics, forward and inverse | 60 min | Optional | [03](03_leg_kinematics.md) |
| 4 | Sensing tilt | 60 min | Optional | [04](04_sensing_tilt.md) |
| 5 | Servos, zeros and timing | 60 min | Yes, held or hung | [05](05_servos_and_zeros.md) |
| 6 | Balance control | 75 min | Optional | [06](06_balance_control.md) |
| 7 | Designing a step | 60 min | No | [07](07_designing_a_step.md) |
| 8 | Testing on hardware | 75 min | Yes | [08](08_testing_on_hardware.md) |
| 9 | Open challenge: make the step repeatable | Project, 2 to 4 sessions | Yes | [09](09_open_challenge.md) |

Lessons 1 to 4 and 7 can be done with a laptop alone. Answers, common mistakes and a marking guide are in [instructor_notes.md](instructor_notes.md).

## Materials

- **Per group of 2 to 4:** one assembled robot (rev K, parts list in `analysis/cad/PART_REGISTER.md`), a charged 18650 cell, a Windows PC with Bluetooth and MATLAB R2019b or later (the team uses R2024a), the `pc_controller` folder.
- **No robot?** `biped_controller('sim')` runs the same app against a simulated robot, with the same rules and refusals. Lessons 3 to 6 say where it can stand in.
- **Exercise code:** the six functions in [`matlab/`](matlab/). None needs a toolbox.
- **The interactive Balance Lab:** `docs/site_slides/balance_lab.html`, a point-mass model in the browser (Lesson 1).
- **For the hardware labs:** a way to hang or hold the robot (a helper's hand is enough), a webcam or phone to film, a table or floor with a non-slip surface.

## Safety rules for every hardware session

These are the project's own rules; the firmware enforces the first three.

- The robot starts **LOCKED** and refuses motion until it is unlocked. It locks itself after 3 s without a signal from the PC.
- **Esc** in the app makes the servos go limp at once. Keep a hand near it whenever the robot is unlocked.
- A fall locks the robot. Stand it up, press Reset, then Unlock.
- Stop and charge when the battery reads under 3.5 V.
- Hold or hang the robot for anything new. Only go hands-off for something that already worked with the robot held.
- One person watches the robot and is ready to catch it; one person runs the PC. The data cannot see a catching hand, so the watcher says out loud whether they touched it, and it goes in the notes.
- Film every trial.

## Assessment

- **Short exercises** at the end of each lesson (answers in the instructor notes).
- **Two lab reports:** Lesson 5 (servo zeros) and Lesson 8 (a test plan, its result, and what it does and does not show).
- **Project report** for Lesson 9, marked with the guide in the instructor notes. The marks are for the method and the honesty of the report, not for whether the robot stepped.

## How this module maps to the site page

`docs/site_slides/index.html` presents the same material as slides. Lessons 1 and 2 go with "Equations of motion" and the Balance Lab; 3 with "Inverse kinematics"; 6 with "Gain-scheduled LQR"; 7 with "Gait generation" and "Designing for balance"; 8 with "Test and tune" and "Troubleshooting"; 9 with "Challenges and next steps".
