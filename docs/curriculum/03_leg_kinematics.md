# Lesson 3: Leg kinematics, forward and inverse

**Time:** about 60 minutes. **Needs:** a laptop with MATLAB. The app in simulated mode for the last activity.

## What you will be able to do

- Compute where the knee and foot are from the hip and knee angles (forward kinematics).
- Compute the angles that put the foot at a chosen point (inverse kinematics), and say when there is no answer.
- Read the robot's pose off the app's Robot view and check it by hand.

## Forward kinematics

Seen from the side, each leg is two links of 100 mm joined at the knee. Put the hip at the origin, `x` forward and `y` up. With `a` the thigh's angle from straight down and `b` the shin's (both positive when the lower end is forward):

```
knee = 100 * [ sin(a), -cos(a) ]
foot = knee + 100 * [ sin(b), -cos(b) ]

a = qh - pitch
b = qh + qk - pitch
```

`qh` is the hip servo's angle, `qk` the knee servo's, and `pitch` the chassis tilt. The servos set `qh` and `qk`; gravity and the floor decide `pitch`.

## Inverse kinematics

Going the other way, for a foot target `(x, y)` with the chassis level:

```
d^2      = x^2 + y^2
cos(qk)  = (d^2 - 100^2 - 100^2) / (2 * 100 * 100)
qk       = -acos(...)                      % the knee bends forward, so the shin swings back: qk <= 0
qh       = atan2(x, -y) - atan2(100 sin(qk), 100 + 100 cos(qk))
```

There are two mirror-image answers (knee forward or knee back). This robot's knee bends forward, which is the `qk <= 0` branch. There is no answer when the target is further than 200 mm from the hip.

## Activity 1: by hand, then check (20 minutes)

1. With the chassis level, `qh = 30°` and `qk = -60°`, compute the knee and the foot position on paper.
2. Check with `leg_fk(30, -60, 0)`.
3. Now ask for the foot directly under the hip, 180 mm down: `[qh, qk] = leg_ik(0, -180)`. Before running it, predict the sign of each angle.
4. Feed the answer back into `leg_fk` and confirm the foot lands at (0, −180).

## Activity 2: a foot path (15 minutes)

Plan a simple lift: the foot goes from (0, −195) straight up to (0, −150) and back down, in 20 points.

```matlab
y = [linspace(-195, -150, 10), linspace(-150, -195, 10)];
for k = 1:numel(y), [qh(k), qk(k)] = leg_ik(0, y(k)); end
plot(qh), hold on, plot(qk), legend('hip', 'knee'), ylabel('deg')
```

Look at the knee angle at the top. The robot's knee servo allows −85.5° to +15°.

## Activity 3: read the app's Robot view (15 minutes)

In MATLAB, from the `pc_controller` folder:

```matlab
biped_controller('sim')
```

Press Connect, open the **Robot view** tab, then Unlock and Walk. The tab draws the robot from the tilt and the joint angles it is sent, and the text line gives the four angles and whether each foot is on the ground.

Press Stop, read the four angles, and compute the left foot's position with `leg_fk`. Does it agree with the picture?

The simulated robot's walk is a plain animation, not the real gait: it is there so you can practise reading the display.

## Exercises

1. `leg_ik(0, -180)` gives `qh = +25.84°`, `qk = -51.68°`. Explain why `qk` is exactly `-2 * qh` for a target straight below the hip.
2. What do you get for a target at (0, −200)? At (0, −205)?
3. The real gait folds the swinging knee to 82°. Using the forward kinematics, how far above its straight position is the foot when the thigh is vertical and `qk = -82°`?
4. The Robot view says "it is a calculation, not a camera". It uses the angles the robot was told to go to. Name two things that would make the real leg differ from the picture.

## A caution that returns in Lesson 9

Exercise 4 is not a detail. The team measured about 2 mm of free movement at the foot from looseness in the joints. Two degrees of looseness moves the contact point by about 7 mm, and the foot's tab is only 41.6 mm long. A position worked out from commanded angles can look identical in two runs that end differently.
