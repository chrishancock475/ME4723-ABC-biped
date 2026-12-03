# Lesson 5: Servos, zeros and timing

**Time:** about 60 minutes. **Needs:** the robot, held or hung so its feet are off the table, and the app. First lab report.

## What you will be able to do

- Explain how a hobby servo is commanded and what limits how finely and how often.
- Set each joint's zero so that "angle 0" means the leg points straight down.
- Explain why a zero error matters more on this robot than its size suggests.

## How the servos are driven

- A hobby servo is told where to go by the width of a pulse, about 1500 µs at mid travel.
- On this robot one degree of joint angle is about 11.1 µs of pulse (2000 µs for 180°).
- The pulses come from the Motor Carrier's co-processor, running the team's own firmware so that all four servos get a 1 µs resolution pulse in the same 20 ms frame (50 frames a second).
- The balance controller on the Nano runs 200 times a second, but a new command only reaches the servos at the next frame: up to 20 ms later.

So the finest step is about 0.09° and the freshest command is, on average, 10 ms old before the servo even starts to move.

## What a zero is

Servo horns only fit on the spline every few degrees, and no two servos are centred alike. The firmware therefore stores, for each joint, the pulse width at which the link points straight down: its **zero**. Every angle the gait asks for is measured from there.

The zeros on the team's robot on 2 December 2026 were 1282, 1467, 1209 and 1489 µs (left hip, left knee, right hip, right knee). Yours will differ.

## Why it matters

From Lesson 2, the contact point moves 3.49 mm for every degree of shin angle. A knee zero that is 2° off moves the contact 7 mm, and the tab under the foot is only 41.6 mm long. A hip zero error leans the whole robot.

## Lab: set the zeros (40 minutes)

Work in pairs: one holds the robot, one runs the PC. Hang the robot or hold it by the chassis with both feet clear of the table. Keep a hand near **Esc**.

1. Start `biped_controller` and press **Connect**. Open the **Servo zeros** tab.
2. Press **Read from robot** and write down the four zeros you start with.
3. Press **Left leg straight**. Look at the left leg from the side. Nudge the hip, then the knee, 1° or 0.2° at a time, until the thigh and shin form one straight line pointing straight down from the chassis.
4. Press **Right leg straight** and do the same.
5. Look from the front as well. The legs cannot be adjusted sideways, but note anything you see.
6. Press **Rest pose**, then **Save for firmware**. The app writes `pc_controller/zeros_for_firmware.txt` with the new line and the change per joint.

The new zeros act at once but are lost when the robot is switched off, until they are built into the firmware. Ask your instructor before any firmware install.

### What to hand in

- The four zeros before and after, and the change in degrees for each joint.
- How you judged "straight down" (by eye, a set square, a plumb line, a photo) and how repeatable it was: have your partner redo one leg without seeing your numbers, and compare.
- The contact shift, in millimetres, that your largest change corresponds to.

## Extension: watch one joint move (15 minutes)

Open **Motors...** and move one servo slowly with its slider. Listen and watch.

- Is there a small range where the slider moves and the leg does not? That is the servo's dead band plus the looseness in the joint.
- Push the foot gently by hand with the servo holding. How far does it give?

## Exercises

1. One degree is 11.1 µs. A zero changes from 1198 to 1209 µs. How many degrees is that, and how far does it move the contact point if the joint is a knee?
2. The controller computes 200 commands a second and the servos accept 50. What happens to the other 150?
3. Two students zero the same leg and differ by 0.6° at the knee. Is that good enough? Use the tab length to argue either way.
4. Why does the lab have you hold the robot in the air, when it will be used on the floor?

## For the instructor

A firmware install over USB erases settings saved on the robot, and the team's firmware is too large for the Bluetooth update. Zeros set in this lab therefore last until power-off unless you rebuild the firmware with them. That is fine for the lab: the learning is in the procedure and the repeatability check.
