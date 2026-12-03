# Lesson 4: Sensing tilt

**Time:** about 60 minutes. **Needs:** a laptop with MATLAB. The robot (or the bare Nano 33 IoT) for the optional lab.

## What you will be able to do

- Explain what a gyro and an accelerometer each get right and wrong about tilt.
- Describe the complementary filter the robot uses, and predict its error from a gyro offset.
- Explain why the robot must stand still for two seconds when it is switched on.

## Two sensors, two problems

The Nano 33 IoT carries an IMU with both sensors.

- **The accelerometer** measures the direction of gravity. Standing still, that gives the tilt directly. Moving, it also measures every shake and bump, so it is noisy and briefly wrong.
- **The gyro** measures how fast the board is turning. Add up the rate over time and you get the tilt. It is smooth and fast, but any small offset in the rate adds up without limit.

## The complementary filter

The robot combines them: follow the gyro from moment to moment, and pull the answer slowly toward the accelerometer. In the firmware (`firmware/biped_walker/Imu.h`), 200 times a second:

```
pitch = pitch + rate * dt
pitch = pitch + (dt / tau) * (accPitch - pitch)
```

`tau` is the time constant of the pull. A short `tau` trusts the accelerometer more (noisy during motion). A long `tau` trusts the gyro more (smooth, but slow to forget an error).

## What a gyro offset does

If the gyro reads `b` degrees per second too high while the robot is still, the first line keeps adding and the second keeps pulling back. They settle where they cancel:

```
steady error = b x tau
```

That is not a small effect on this robot. On 2 December 2026 the robot was switched on while being set down. Its start-up measurement of the gyro offset came out about 1.4°/s wrong. With `tau = 5 s` it reported 9° of tilt while resting at about 2°, and the test script, which only starts within a few degrees of upright, refused to run.

## Activity 1: see it in MATLAB (15 minutes)

```matlab
tilt_filter_demo(0.5, 5)     % offset 0.5 deg/s, tau 5 s
tilt_filter_demo(0.5, 1)     % the same offset, tau 1 s
tilt_filter_demo(1.4, 5)     % the 2 December case
```

Each call plots the estimate for a robot standing perfectly still and prints where it settles.

## Activity 2: the trade (15 minutes)

`tau = 1 s` gives five times less offset error than `tau = 5 s`. So why did the team use 5 s for the one-leg tests?

When the robot shifts its weight before lifting a leg, the chassis accelerates. The accelerometer reads that as tilt. With `tau = 1 s` the estimate dipped 1° to 3° backward just before the lift; with `tau = 5 s` the dip went away. A longer `tau` hides the accelerometer's mistakes and exposes the gyro's.

Discuss: which error would you prefer, and what could you do about the other one?

(The team's answer: keep `tau = 5 s`, and measure the gyro offset again once the robot is standing still, just before each test.)

## Optional lab: measure a gyro offset (20 minutes, robot or bare board)

1. Start `biped_controller`, connect, and open **IMU calibration...**.
2. With the robot standing still, run the gyro bias step. Note the pitch and roll before and after.
3. Switch the robot off. Switch it on again while gently rocking it for the first two seconds. Read the tilt. Then stand it still and run the gyro bias step again.

Record all the readings. The firmware refuses a bias measurement if the robot moved too much during it; if you see that message, note it and repeat.

## Exercises

1. The team's bench calibration found gyro offsets of 0.60, −0.18 and 0.23 °/s on the three axes before correction. With `tau = 5 s`, what tilt error would the largest one cause if it were not removed?
2. The filter runs at 200 Hz, so `dt = 0.005 s`. With `tau = 1 s`, what fraction of the gap to the accelerometer does it close each step? After one second?
3. A robot stands still but its estimate drifts steadily by 0.2° every second and never settles. Which line of the filter is missing?
4. Why does the firmware measure the gyro offset at start-up at all, when it could use the bench values?

## Take-away

A sensor reading is a model too. The tilt the robot "knows" is the output of a filter with a time constant and an offset, and the rest of the control acts on that number, not on the true tilt.
