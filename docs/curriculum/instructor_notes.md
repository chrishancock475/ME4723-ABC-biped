# Instructor notes

Answers to the exercises, what students usually get wrong (my expectation; these lessons have not been taught yet), and a marking guide. Every number is from the project's records or from the functions in `matlab/`, run on 2026-12-03.

## Before the first session

- Run `biped_controller('sim')` once on each PC and open every tab. It needs no hardware.
- Run each function in `docs/curriculum/matlab` once (the calls are in the lessons).
- Charge the cells. Check each robot stands: unlock, 10 s, rest, lock.
- Read the safety rules in `README.md` aloud at the first hardware session.

## Lesson 1

1. `Tc` = 0.119 s at 140 mm and 0.175 s at 300 mm. The taller robot is easier: it falls more slowly. It seems backwards because tall things look tippy; they are easier to *knock* over, but slower to *fall*.
2. The capture point is `5 + 0.1195 x (-30) = 1.4 mm`, still ahead of the foot contact at 0. The mass slows as it comes back but never reaches the contact, then falls forward. It would need more than 42 mm/s backward to get there.
3. `exp(0.08 / 0.12)` = 1.95: the error has about doubled.
4. Any of: where on a shaped foot it touches, what the swinging leg's mass does, sideways balance, how fast the servos can move.

*Likely mistake:* treating `Tc` as "the time to fall". It is the time for an error to grow by a factor of `e` (2.7).

## Lesson 2

1. −23.5 mm is on the sole but 0.6 mm off the rear end of the tab. For −16.5 mm the shin angle must be 4.73°, so the chassis tilts 2.0° forward.
2. 3.49 mm per degree.
3. At 13.4° with the top **forward** (the contact moves toward the toe as the robot leans forward).
4. About 5.8 s (8.3 half swings of 0.7 s). Lifting a leg while the robot is still rocking by more than 6° means the contact will leave the tab during the swing.
5. The contact point rolls along the floor as the robot rocks, so it is not a pendulum on a fixed pivot. What sets the period is how far the centre of mass is below the centre of the sole's arc (about 59 mm) together with how the mass is spread, not the robot's height.

*Likely mistake:* the sign of the tilt in the contact formula. Have them check with `leg_fk(0, 0, 5)`: leaning forward gives a positive contact (toward the toe).

## Lesson 3

Activity 1: knee (50.0, −86.6), foot (0.0, −173.2).

1. With the foot directly under the hip and equal links, the leg is an isosceles triangle: the thigh leans forward by `qh` and the shin must lean back by the same angle, so the knee turns `-2 qh`.
2. (0, −200): `qh = qk = 0`, the leg straight. (0, −205): no solution; `leg_ik` reports that the point is out of reach.
3. Foot at `-100 - 100 cos(82°) = -113.9 mm`: 86 mm above its straight position.
4. Any two of: looseness in the joints, the links bending, the servo not having arrived yet, a wrong servo zero, the foot not on the floor at all.

## Lesson 4

1. 0.60 °/s x 5 s = 3.0°.
2. `dt / tau` = 0.005 per step. After 200 steps: `1 - 0.995^200` = 63 %.
3. The second line: nothing pulls the estimate back to the accelerometer, so the gyro offset adds up for ever.
4. The offset changes with temperature and from day to day. The bench values are a starting point; the start-up measurement removes what is there now. That is also why the robot must be still for it.

Activity 2 has no single right answer. Good answers name a cost on each side and a way to reduce one of them (re-measuring the offset when still, or switching `tau` between standing and stepping).

## Lesson 5

1. 11 µs / 11.1 = 1.0°; at a knee that is 3.5 mm of contact.
2. They are overwritten: only the latest command at each frame is sent. The controller still benefits, because its own estimate of where the servo is stays current.
3. 0.6° is 2 mm of contact. Against a 41.6 mm tab that is small; against a 2.4 mm margin at the lift it is not. Either argument is acceptable if it uses the numbers.
4. On the floor the legs carry weight, the joints take up their looseness in one direction, and the robot leans; you could not tell a zero error from sag.

**Lab report marking (10):** readings before and after with units (2); a stated method for "straight down" (2); the repeatability check actually done, with both numbers (3); the contact shift worked out correctly (2); clear notes of anything odd (1).

## Lesson 6

Activity 1: 73 to 83 ms; about two thirds of `Tc`; 0.40 to 0.45 of a period, roughly 145° to 165°.

1. All zeros: that joint never corrects. One very large number: that joint over-reacts to one error, saturates at its limit and is likely to oscillate.
2. It no longer damps motion at 5.45 Hz. That is acceptable because a fall is slow (below about 3 Hz), where the rate feedback is untouched.
3. The chassis has time to settle after each small hip movement, so the loop sees the result of its action and not its own transient. The loop gain at the frequency of the self-effect is lower.
4. Which way it pushes against the hand, and whether it buzzes or fights: direction and feel. The recorder shows numbers; it cannot say "that felt wrong".

Activity 2: with 0.5 the swing is gone in about three half swings; with 0.2 in one. A slow push changes where the robot wants to rest while it is mid-swing, which adds energy to a swing that almost nothing removes.

## Lesson 7

Activity 1: the sums are 9.3, 8.8, 9.1 and 9.5 mm: nearly constant. The sum equals (lift contact + step) minus the tab's **front** end; the rear end cancels. So only the front end of the tab changes it. With the tab 4 mm toward the heel every margin gains 4 mm and the gaps stay: 3.9 / 6.4 / 8.7 / 11.1 mm. A defensible choice is 48 mm (6.4 mm margin, 6.4 mm gap).

Activity 3 (`Bd48`): margins 2.4 mm at lift-off and −6.8 mm at touch-down; contact −20.4 to +24.7 mm; swinging tab 8.2 mm over the standing tab; peak joint speed 350 °/s. The negative margin is at touch-down, when the landing foot already carries weight.

1. Both tabs lie in the same strip under the midline. A longer tab needs a longer step to clear the other one, and a longer step moves the contact further along the sole.
2. The gap between the tabs fell from 9.4 to 6.4 mm, and the robot walks more slowly.
3. It would help the disturbance at the lift (Lesson 6). It does nothing for looseness, the tilt estimate or the zeros.
4. Any two of: the simulation lets the legs pass through each other; it holds in cases where the robot falls; it did not show the knee shake; a loop that passed in it was unstable on the robot.

## Lesson 8

1. Honest: "It stood for 10 s in two runs out of three; in the third it fell at the unlock from a rest tilt of X°." Tempting: "It stands."
2. More than a handful. A run of successes can end, and two runs that measure the same can differ in what was not measured.
3. Once you have seen the result you will find a reason it was what you expected.
4. Saves: the PC freezes or the link drops while the robot is unlocked. In the way: a long pause in a script, or debugging with a breakpoint.

**Lab report marking (10):** a prediction with a number, written before (2); three complete sets of readings (3); a video frame per run and the touched / not touched note (2); the paragraph separates what was seen from what is claimed (3).

## Lesson 9: marking guide (20)

| | Marks |
|---|---|
| A clear question and a prediction with numbers, written first | 3 |
| One change, with everything else recorded and held fixed | 3 |
| The test ladder followed; nothing hands-off before it worked held | 3 |
| Enough trials, baseline and change, every one in the table | 4 |
| Conclusions that the evidence supports, with the limits stated | 4 |
| Failures and unexplained results reported plainly | 3 |

Do not mark on whether the robot stepped. A group that shows carefully that their idea did not help has done the assignment.

## Open items for the team

- **TEAM:** confirm the audience and the module number.
- **TEAM:** session lengths are estimates; nobody has taught these.
- **TEAM:** decide whether students may install firmware, or whether the instructor does it.
- The site page (`docs/site_slides/index.html`) and these lessons should be kept in step when the robot's status changes; the status table in `README.md` is the one place to edit first.
