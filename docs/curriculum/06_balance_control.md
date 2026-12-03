# Lesson 6: Balance control

**Time:** about 75 minutes. **Needs:** a laptop with MATLAB. The robot for the optional demonstration.

## What you will be able to do

- Describe what a balance controller does with the tilt and the tilt rate.
- Add up the delays in a real control loop and say why they matter.
- Explain, with two real cases from this robot, how a control loop can make things worse.

## What the controller does

Two hundred times a second the Nano:

1. reads the tilt and the tilt rate from the IMU (Lesson 4);
2. compares them, and the four joint angles, with what the gait plan expects at this moment;
3. adds a small correction to each joint command: a weighted sum of those errors;
4. sends the commands to the servos.

Written compactly, with `x` the list of ten errors (tilt, tilt rate, four joint angles, four joint rates) and `u` the four corrections:

```
u = -K x
```

`K` is a table of weights, 4 rows by 10 columns. The team computes it in MATLAB with `lqr` (Control System Toolbox), which finds the weights that keep the errors small without asking the servos for too much. Because the robot is a different machine on one foot than on two, there is a different `K` for each of 64 moments of the step: **gain scheduling**.

You do not need the toolbox for this lesson. What matters is the idea: push back against the error in proportion to it, and against how fast it is growing.

## Why the rate matters

Correcting on tilt alone is like steering a boat by looking only at where it points: by the time you react it has swung past. The rate term reacts to the motion before the error is large. It is what damps the swing.

It is also the fragile part, because rate signals are noisy and every filter that cleans them adds delay.

## Activity 1: add up the delays (15 minutes)

These are the team's estimates for this robot.

| Where | Delay |
|---|---|
| Low-pass filter on the gyro rate (8 Hz) | about 28 ms |
| Smoothing of tilt and rate | 10 ms |
| Control loop (200 Hz) | 5 ms |
| Waiting for the next servo frame (50 Hz) | about 10 ms on average |
| The servo itself | 20 to 30 ms |

1. What is the total?
2. From Lesson 1 the time constant on a point foot is 0.12 s. What fraction of that is the delay?
3. A swing at 5.45 Hz has a period of 183 ms. What fraction of a period is your total delay, and how many degrees of phase is that?

## Case 1: the knee shake (a filter that caused an oscillation)

On one leg, with the knee correction at full strength, the standing knee swung back and forth at 5.45 Hz. The team recorded it at 100 samples a second: the knee correction moved 14.6° peak to peak, and its peaks lined up with the peaks of the tilt *rate*, not the tilt.

The 8 Hz filter on the rate delays a 5.45 Hz signal by about 60°. Add the servo's own lag and the rate correction arrives so late that it pushes with the motion instead of against it.

The fix was to take that one frequency out of the rate signal with a narrow **notch** filter at 5.45 Hz. The swing dropped to 3.4°.

Speeding the filter up was tried too (8 Hz to 20 Hz). The shake moved to 6.4 Hz and stayed: the servo's lag was enough to carry it.

## Case 2: a loop that chased its own effect

The team tried a loop that turned both hips to move the foot's contact point back to a target. It threw the robot over in the first second of standing.

The contact point is worked out from the joint angles and the chassis tilt (Lesson 2). The tilt sensor is on the chassis. Turning the hips quickly tilts the chassis, which changes the computed contact by 3.5 mm per degree, which the loop read as a new error, and reversed, harder each time.

A loop that changes the very thing it measures, faster than the thing settles, feeds itself.

## Activity 2: damping, or the lack of it (15 minutes)

```matlab
rocker_swing(10, 1.4, 0.94)
```

The robot's rocking on its soles loses only 6 % per half swing: a damping ratio of about 0.02.

1. Change the third argument to 0.5 and to 0.2. How does the plot change?
2. A slow loop that only pushes toward a target was tried on this rocking robot. In simulation it found the right average and tripled the swing. Using the plot, explain why pushing slowly on something that rocks freely makes it rock more.

## Optional demonstration (robot, 10 minutes)

With the robot standing and unlocked, tilt the chassis a few degrees forward by hand and let go. Watch the legs, and watch the tilt chart in the app. Then press **Rest** (balance off, servos holding) and do the same. Compare the two charts.

## Exercises

1. In `u = -K x`, what would a row of `K` that is all zeros do? A row with one very large number?
2. The notch removed the 5.45 Hz motion from the rate signal. What does the controller no longer do at that frequency, and why is that acceptable? (A fall develops over about half a second.)
3. Case 2 failed with a loop time constant of 0.3 s and survived in simulation at 3 s. Why does slowing a loop down help with this kind of fault?
4. The team's rule after these cases: a new control loop is tested first with the robot held in someone's hands and the recorder running. What two things can the person holding it tell you that the data cannot?
