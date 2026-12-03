# Lesson 9: Open challenge: make the step repeatable

**Time:** a project of 2 to 4 sessions. **Needs:** the robot, the app, the project repository, a camera.

This is not a lab with a known answer. It is the problem the team had not solved when this module was written. Your result may be "it did not work, and here is what we learned", and that can earn full marks.

## Where things stand (3 December 2026)

- The robot stands reliably.
- It has balanced on one leg, hands off, for about 7 s, several times.
- It has taken **one** whole step and stayed standing: once in five tries with the 48 mm gait.
- It does not walk.

## What is known about why

1. **The margin is small.** With the 48 mm gait the standing foot's contact is 2.4 mm inside the rear end of its tab when the other foot lifts (Lesson 7).
2. **The lift disturbs the robot.** The tilt is thrown back by 4° to 10° as the leg comes up. The tab allows about 6° of rocking either way (Lesson 2).
3. **The rocking is almost undamped.** 6 % lost per half swing (Lessons 2 and 6). A robot thrown back 10° comes forward through upright and can leave the other end of the tab.
4. **The starting position cannot be measured well enough.** Two runs that started from the same computed contact, within 0.1 mm, ended in a whole step and in a fall. The contact is computed from commanded angles; looseness in the joints moves the real one by several millimetres (Lesson 3).
5. **The simulation does not settle it.** It holds and steps in cases where the robot falls, and it lets the legs pass through each other.

## Things the team tried, and what happened

| Change | Result |
|---|---|
| Shorter step, 51 to 48 mm | Less lean needed; the one whole step. Still 1 of 5 |
| A forward lean before the lift, removed as the leg comes up | One-leg balance 4 of 4 with the 51 mm gait; on the 48 mm gait the same method gave 1 whole step in 5 |
| A slow loop that centres the contact on one leg | Recovered the lift in one run; overshot forward in another |
| The same loop on two feet, fast | Threw the robot over in the first second |
| A loop tilting the chassis to place the contact | Worse than no loop in simulation; never run on the robot |
| A damper on the rocking with both feet down | Pushed the right way in a held test; not proven on a landing |

## Directions you could take

Pick one. Each has a first step you can do without risking the robot.

- **More margin.** Fit the shins with the tab 4 mm toward the heel (105-L, 111-B) and repeat the team's standing and one-leg tests. First step: redo the table in Lesson 7 for those shins.
- **A gentler lift.** A gait with the lift slowed from 0.78 s to 1.5 s is already generated (`analysis/results_bal_Bd48L15`). First step: compare its summary with `Bd48`'s and predict the effect on the tilt at the lift.
- **Less looseness.** Measure the free movement at each joint, find the worst, and stiffen it. First step: the "watch one joint move" extension in Lesson 5, with a ruler.
- **A real contact measurement.** A switch or a strip of foil under each end of the tab would tell the robot which end it is leaving. First step: a design sketch and a bench test off the robot.
- **Damping.** Find a way to make the rocking die out faster: mechanical (a softer pad under the sole) or by control. First step: `rocker_swing` with different decay values, and the question "what decay would keep a 10° throw inside ±6°?"

## What you must do, whatever you choose

1. **Write the plan first:** what you will change, what you expect, how you will know, with numbers.
2. **Climb the ladder** from Lesson 8. Nothing goes hands-off before it has worked held.
3. **Change one thing.** Keep the firmware version, the settings and the servo zeros the same otherwise, and write them down.
4. **Run it enough times.** At least five trials of the baseline and five of your change, alternating if you can.
5. **Film every trial** and note whether anyone touched the robot.
6. **Report what happened,** including the runs that failed and anything you cannot explain.

## What to hand in

A report of at most four pages:

- the question and your prediction;
- what you changed, and what you held fixed;
- a table of every trial: settings, start readings, outcome, touched or not;
- what the evidence supports, and what it does not;
- what you would do next.

## A note on honesty

The team's notes for this project record their own wrong turns: a number quoted from the wrong line, a firmware build with the wrong table, a control loop that made the robot worse, a claim that had to be withdrawn the same evening. They are in the notes because the next person needs them. Write yours the same way.
