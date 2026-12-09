# Judges' script: Team ABC biped (G02)

**Team Autonomous Biped Controls | Inverted Pendulum Based Balancing Bipedal Robot, G02.**
Daniel Andre, Chris Hancock, Chijindum Nwagwu, Marino Serna. Advisor: Dr. Carl Hoover. ME 4723.

Written 2026-12-06 from the repo's notes and logs. Lines marked **[CONFIRM]** have a number I could not check; settle them
before the day. The one-page summary is `JUDGES_CHEAT_SHEET.md`.

How to use it: the pitch is about 3 minutes spoken (about 420 words at 140 words a minute). Say it while the robot stands
on the table, then run the demo. If a judge has one minute, give section 1 and show the self-righting push.

---

## 1. The 3-minute pitch

**Hook (15 s). Robot standing, locked.**
> Stand on one foot without leaning sideways. You can't, and neither can a simple robot. This one can.

**The problem (35 s).**
> Balance and walking are taught on paper, or on research humanoids that list for about fourteen thousand dollars
> **[CONFIRM price]**. We wanted a walking robot a class can build from the Arduino kit it already owns.
> The catch is the kit's size: four small servos. That gives each leg a hip and a knee and nothing else. No ankles, no
> sideways joint. With flat feet, the robot's weight sits 31 millimetres outside the foot it stands on. Lift a leg and it tips.

**What we built (40 s). Point at the parts as you name them.**
> A 3D-printed biped, about 215 millimetres tall and under half a kilogram. Four micro servos drive the hips and knees
> directly. One battery cell hangs 70 millimetres below the hips to keep the weight low. The brain is an Arduino Nano 33
> IoT: it reads its tilt sensor 200 times a second and sends servo commands 50 times a second. A laptop or a phone drives
> it over Bluetooth.

**The idea (40 s). Pick up a foot or the spare shin.**
> The trick is the foot. The sole is an arc of 200 millimetres radius, and the leg is 100 plus 100, so a straight leg rolls
> like a wheel centred on the hip. Standing takes almost no servo torque. Then a tab under each foot reaches 20
> millimetres past the middle of the robot. That moves the balance point from 31 millimetres outside the foot to 15
> inside it. That is how it stands on one leg with no joint that can lean.

**How it balances (30 s).**
> On top of that shape sits the control. A gain-scheduled LQR balances the robot like an inverted pendulum, with
> different gains at each point of the step. A model inside the controller predicts the motion its own corrections cause
> and takes it out of the sensor reading, which stopped a knee shake that filters alone could not.

**How well it works (40 s). Start the walk, or play the clip.**
> It stands by itself. Tilt it about ten degrees and let go, and it rights itself with the motors doing nothing. It
> balances on one curved foot for four to five seconds. And it walks: four steps hands-off in one run, repeatedly, six
> steps at best, and twenty-four steps in a row over six attempts without a fall.
> It is slow, about eleven seconds a step, because it stops and re-balances after every step. And it is fussy: one degree
> of error in a servo's zero, or a floor that slopes two degrees, is enough to make it fall.

**Close (10 s).**
> So: a walking, self-balancing biped a class can build for under two hundred dollars of parts. Walking is as easy as
> ABC. Almost.

---

## 2. The demo, in order (about 4 minutes)

Each step works by itself, so stop after any of them if time runs out. Steps 1 to 3 do not need the robot to walk.

| # | Show | Say | If it goes wrong |
|---|---|---|---|
| 1 | **Self-righting.** Robot locked. Tilt it about 10° forward and let go. | "No motors. The curved sole puts the weight below the centre of the arc, like a roly-poly toy." | It always works under about 10°. Do not go to 15°: it went over at 15° in our test. |
| 2 | **Stand and balance.** Unlock from the app. Show the live tilt chart. | "It boots locked and refuses to move until it is unlocked and calibrated. Now the balance is on: watch the tilt chart." | If it will not unlock, it needs the gyro still for 2 s: set it down and try again. |
| 3 | **The foot.** Hold the spare shin against the robot's leg. | "200 millimetre arc, centred on the hip. And this tab is what lets it stand on one leg." | — |
| 4 | **Walk four steps.** Start the Walk sequence. Hands off. | "Each step: rock the weight onto one foot, fold the knee to lift, carry, set down, then stop and re-balance." | If it falls: "That is the margin we told you about." Play the clip (below) and move on. Do not retry more than once. |
| 5 | **Safety.** Close the app or walk the laptop away. | "It lost its computer, so after three seconds it locked itself." | — |

**Before the judges arrive:** hard, flat, level floor or table (not carpet, not across a tile joint). Check the spot is level by
reading the robot's tilt, turning it 180° and reading again: the two readings should agree within half a degree. Battery
above 4.0 V. One stand test. One four-step walk.

**Clips to have open** (on this PC):
- Four steps in 57.9 s, 2026-12-06 09:47: `pc_controller/tests/logs_cam/first_walk_20261206_094759.mp4`
- Six steps in one run, 2026-12-05 22:49: logs only in `pc_controller/logs/walkseq_20261205_224904/`; no video was saved with that run, so do not promise footage of it
- Planned gait animation: `docs/expo_video/06_planned_gait.mp4` (an earlier variant of the same gait)
- B-roll: `docs/expo_video/broll_montage.mp4`

---

## 3. Questions judges are likely to ask

**What problem does it solve, in one sentence?**
It makes legged balance teachable on hardware a class can afford: a walking biped built on the Arduino Engineering Kit
with 3D-printed parts, where the usual alternative is a simulation or a research robot.

**How do you know it solves it?**
Against our own targets:

| Target | Result |
|---|---|
| Built on the kit's boards and micro servos | Yes: Nano 33 IoT, Motor Carrier, four micro servos, one 18650 cell |
| Under 1.5 kg | About 0.47 kg (mass model; **[CONFIRM by weighing]**) |
| Stands alone for 30 s | Stands by itself in every test; **[CONFIRM one timed 30 s stand]** |
| Walks several body lengths | Not yet. Best single run: six steps of 48 mm planned, about 0.29 m, a little over one body height |
| Safe | Boots locked, needs unlock and calibration, locks after 3 s without the PC, locks on a fall |

Say the fourth row plainly. It is the honest gap.

**Why LQR and not PID or MPC?**
The robot is an inverted pendulum with four joints that all affect the tilt. LQR gives one set of gains for all four
from a model, and we schedule those gains over 64 points of the step because the robot's shape changes as it walks. A PID
version was built and does not walk on this robot. MPC would need more computing than the Nano has at 200 Hz.

**What is the "predictive" part? Is it MPC?**
No. It is internal model control, the same idea as a Smith predictor. The controller's own knee correction turns the
chassis by about 0.2° per degree, about 10 ms later. A small model predicts that and subtracts it from the tilt reading
before the balance sees it, so the balance only answers motion it did not cause.

**Why this gait and not a standard foot trajectory?**
With no ankle, the standing foot is a rolling arc, so where the body is depends on the standing leg, not on the swing
foot. We plan the weight first: the joint paths are whatever keeps the contact point on the tab, and the swing foot
lifts by folding the knee, travels level, and comes straight down. It is a quasi-static rolling-contact gait.

**Why is it so slow?**
The micro servos respond at about 6 to 8 Hz and their mounts have 1° to 2° of play. Faster plans that walked in simulation
did not hold up on the robot. Stopping after each step resets the error. The planned step is 3.5 s; with the stop and settle it
takes about 11 s.

**What was the hardest problem?**
Two. Standing on one leg with no sideways joint, solved by the foot tab. And a 5 to 7 Hz knee shake on one leg, which
was the balance loop reacting to its own motion; notch filters moved it but did not remove it, and the internal model did.

**What does it cost?**
About $152 of parts in one robot, or about $169 buying whole packs and spools, tax and shipping not included
(`docs/BOM_price_list.md`, prices read 2026-12-06; read its totals again on the day, the file was still being revised).
The two Arduino boards are $105 of that. For comparison the Arduino Engineering Kit lists at $289 ($231 on sale), and
the kit alone does not build the robot: three more servos, the screws and the filament come on top.

**What are its limits?**
- It does not walk continuously: it pauses and re-balances after each step.
- It needs a hard, flat, level floor. It fails on carpet, and a 1.75° slope made it fall.
- It needs its servo zeros set within about 1°. After a leg is taken apart it has to be re-zeroed.
- The simulation lets the legs pass through each other, so every simulated walk has to pass a separate interference check.

**What would you do next?**
- A floor-slope calibration, so the robot measures the slope and keeps its weight on the tabs. Written and built on
  2026-12-06; not yet proven on the robot.
- Shorter pauses between steps: a faster settle already cut four steps from about 64 s to 58 s in one run.
- With more budget: ankle or hip-roll joints, which is what would make continuous walking practical.

**Who did what?** **[FILL IN: one line per teammate.]**

---

## 4. What not to say

- Not "it walks continuously" and not "it walks reliably". Say "four steps hands-off, repeatedly; six at best".
- Not "model predictive control". Say "internal model control" or "a Smith-type predictor".
- Not "13 degrees" for self-righting. 13° is the analysis limit; the robot came back from 9° and 11.6° and went over at 15°.
- Do not show a clip with the pauses cut out as if it were continuous walking.
- Do not quote the 57.9 s walk as a typical time: it is one run, and its repeat fell.
