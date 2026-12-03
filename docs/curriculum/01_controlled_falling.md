# Lesson 1: Why standing is controlled falling

**Time:** about 50 minutes. **Needs:** a laptop with MATLAB and a browser. No robot.

## What you will be able to do

- Explain in one sentence why a body balanced over a small foot does not stay there.
- Use the linear inverted pendulum model (LIPM) to work out how fast it falls.
- Say what the capture point is and why a narrow foot limits recovery.

## The idea

Stand a pencil on its point. However carefully you place it, it falls, and it falls faster the further it has already gone. A robot balanced over one foot is the same kind of system.

The simplest model treats the whole robot as one point mass at height `h` on a leg with no mass. If the mass is `x` ahead of the foot contact, gravity pulls it further ahead:

```
x'' = (g / h) x
```

The solution grows like `exp(t / Tc)`, where

```
Tc = sqrt(h / g)
```

is the **time constant**: roughly how long you have before a small error becomes a big one.

For this robot the centre of mass is about 140 mm above the floor (141 mm in the team's Rev B plan), so `Tc = sqrt(0.140 / 9.81) = 0.12 s`. A person's is about 0.3 s. Small robots have less time.

The **capture point** is where the foot contact would have to be for the mass to come to rest exactly above it:

```
capture point = x + Tc * (speed)
```

If the capture point is inside the foot, the robot can stop by shifting its weight. If it is outside, it has to take a step or it falls. The point on the floor where the foot pushes is called the **ZMP** (zero moment point); it can only move inside the foot.

## Activity 1: the Balance Lab (15 minutes)

Open `docs/site_slides/balance_lab.html` in a browser. It runs the model above. The default support half-width is 21 mm, about half the length of the tab under this robot's foot.

1. Leave the defaults and press Play. Watch the centre of mass run away.
2. Lower the CoM height. What happens to `Tc`, and to how long it takes to fall?
3. Turn on auto-balance. Raise the start speed until it fails. Note the speed.
4. Halve the support half-width and repeat step 3.

## Activity 2: the same thing in MATLAB (15 minutes)

In MATLAB, change into `docs/curriculum/matlab` and run:

```matlab
lipm_fall(140, 5, 0)      % 140 mm high, starts 5 mm ahead of the foot, at rest
```

It prints the time constant and when the mass is 21 mm from the foot centre, and plots the fall. Then try:

```matlab
lipm_fall(140, 5, -30)    % the same, but moving back toward the foot at 30 mm/s
lipm_fall(70, 5, 0)       % half the height
```

## Exercises

1. Compute `Tc` for a centre of mass at 140 mm and at 300 mm. Which robot is easier to balance, and why does that seem backwards at first?
2. Starting 5 mm ahead of the foot and at rest, the model reaches 21 mm after 0.253 s. Starting 5 mm ahead but moving back at 30 mm/s it takes 0.405 s. Use the capture point to explain why the second case still falls forward.
3. A robot with a time constant of 0.12 s has a control loop that reacts 0.08 s late (sensor filter, servo, and so on). Roughly how much bigger is the error by the time the correction arrives? (Use `exp(delay / Tc)`.)
4. The model has no foot shape, no leg mass and no joints. Name one thing about the real robot it cannot tell you.

## What this model leaves out, and why it matters here

This robot does not stand on a point. Its feet are curved, and the next lesson shows that this changes the picture a great deal: on a curved sole of the right radius the robot rocks instead of falling. The LIPM is still the right first model for the direction it is weakest in, and it is the model most walking robots are designed with.
