# Lesson 2: The curved foot and where it touches

**Time:** about 50 minutes. **Needs:** a laptop with MATLAB. A robot to look at helps.

## What you will be able to do

- Explain why this robot's sole is an arc of 200 mm radius.
- Work out where the sole touches the floor from two joint angles and the body's tilt.
- Say whether that point is on the foot's support tab, and how much rocking the tab allows.

## The design

Each leg has a thigh of 100 mm and a shin of 100 mm. The sole of the foot is not flat: it is an arc of radius 200 mm whose centre lies 200 mm up the shin line. With the knee straight, that centre is exactly at the hip.

So a straight leg is a slice of a wheel with the hip as its hub. Three things follow:

- The hip stays at the same height as the leg rolls.
- The floor pushes on the sole directly below the hub.
- The robot's weight hangs below the hub (the centre of mass is about 59 mm below the hip), so the robot behaves like a rocking chair: tilt it and it rocks back. That is the opposite of the pencil in Lesson 1.

## Where it touches

The lowest point of a circle is directly under its centre. Measure angles from straight down, positive when the lower end swings forward:

- `qh`: the thigh, relative to the chassis.
- `qk`: the shin, relative to the thigh.
- `pitch`: the chassis tilt, positive with the top forward.

The shin's angle from the vertical is `qh + qk - pitch`, and the contact point, measured along the sole from its middle (positive toward the toe), is

```
s = -200 mm x (qh + qk - pitch)        (angles in radians)
  = -3.49 mm per degree
```

The minus sign: swing the foot forward and the floor touches it nearer the heel.

## The tab

A robot with only hip and knee joints cannot shift its weight sideways. With plain feet, the body's midline is 31 mm outside the standing foot, so it tips over as soon as a leg lifts. The fix is a **tab**: a plate under each foot, on the same 200 mm arc, reaching 20 mm past the body's midline.

The tab does not run the whole length of the sole, because the two tabs share the strip under the midline and must not hit each other.

| | Along the sole |
|---|---|
| Sole | −46.6 to +46.6 mm |
| Tab (shin 105-J) | −22.9 to +18.7 mm |

On one leg the robot is only supported sideways while the contact is on the tab. The tab is 41.6 mm long on a 200 mm radius: `41.6 / 200 = 0.208 rad = 11.9°`. **The robot can rock about 6° either way on one leg before the contact leaves the tab.**

## Activity: find the contact (20 minutes)

In `docs/curriculum/matlab`:

```matlab
leg_fk(1.28, 5.46, 0)     % the front leg in the robot's standing pose, chassis level
leg_fk(1.28, 5.46, 2)     % the same pose with the chassis tipped 2 deg forward
leg_fk(2.8, -5.0, -3)     % the standing leg in a one-leg hold, chassis 3 deg back
```

Each call prints the knee position, the foot position, the contact point and whether it is on the tab.

Then see the rocking itself:

```matlab
rocker_swing(10, 1.4, 0.94)
```

This plots the robot let go from 10° with its motors holding still, using the period (1.4 s) and decay (6 % per half swing) the team measured on the robot. The dashed lines are the ±6° the tab allows on one leg.

## Exercises

1. In the standing pose the front leg has `qh = 1.28°`, `qk = 5.46°`. With the chassis level the contact is at −23.5 mm. Is that on the tab? What chassis tilt, and in which direction, puts it at −16.5 mm?
2. How far does the contact move for each degree the whole robot tilts?
3. A straight leg (`qh = qk = 0`) reaches the end of its sole at +46.6 mm. At what chassis tilt? Which way is the robot leaning?
4. From `rocker_swing`: starting at 10°, how long before the swing stays inside ±6°? What does that tell you about lifting a leg while the robot is still rocking?
5. The team measured a rocking period of 1.34 to 1.44 s. A simple pendulum with that period would be about 0.48 m long. The robot is 0.2 m tall. Why is it not a contradiction? (Hint: the pivot moves.)

## Why this matters for the rest of the module

Almost every fall the team recorded in December 2026 was the contact leaving the tab, not the robot toppling like a pencil. Lessons 6 and 7 come back to that.
