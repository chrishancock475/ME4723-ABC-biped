# Lesson 7: Designing a step

**Time:** about 60 minutes. **Needs:** a laptop with MATLAB. No robot.

## What you will be able to do

- Describe the phases of one step of this robot and what each must achieve.
- Explain the trade between step length, margin at the lift, and the clearance between the two feet.
- Read a gait summary and say whether the plan leaves any room for error.

## One step

The gait planner (`analysis/make_balanced_gait.m`) starts from one rule: at every moment the robot's weight is over the point where it touches the floor. It then works out the leg angles that make that true. One step has five phases:

| Phase | What happens |
|---|---|
| Rock | Both feet on the floor; the robot rolls forward on both soles |
| Lift | The rear knee folds; the rear foot leaves the floor |
| Carry | The folded leg travels forward |
| Down | The leg unfolds and comes down ahead of the standing foot |
| Load | The weight moves onto the new front foot |

During lift, carry and down the robot stands on one foot, and from Lesson 2 its contact must stay on that foot's tab.

The gait on the team's robot (called `Bd48`) takes 3.48 s per step: rock 0.71, lift 0.78, carry 0.54, down 0.48, load 0.97. It folds the swinging knee to 82°.

## The trade

The planner reports where the standing foot's contact is at the moment the other foot lifts. With the first gait the team tried (51 mm steps) it was at −23.0 mm. The tab ends at −22.9 mm.

The plan lifted the leg with the contact on the very edge of the tab. Any error backward and the robot fell.

A shorter step moves the lift point forward. But the two tabs lie in the same strip under the body, so a shorter step brings them closer together:

```matlab
tab_margin_table
```

| Step | Margin at the lift | Gap between the tabs |
|---|---|---|
| 51 mm | −0.1 mm | 9.4 mm |
| 48 mm | 2.4 mm | 6.4 mm |
| 46 mm | 4.7 mm | 4.4 mm |
| 44 mm | 7.1 mm | 2.4 mm |

Below about 44 mm the swinging foot's tab passes through the standing foot's tab.

## Activity 1: find the invariant (15 minutes)

1. Add the two columns for each row. What do you notice?
2. The sum is fixed by one dimension of the foot. Which one? (Write the margin as "lift contact minus the tab's rear end" and the gap as "step minus tab length", and add.)
3. The team designed shins with the tab moved 4 mm toward the heel (parts 105-L and 111-B). Redo the table for those. Which step would you choose now, and why?

## Activity 2: what the plan does not know (15 minutes)

The plan assumes rigid links, exact joint angles and a known mass. List what you have already met in this module that breaks each assumption:

- Lesson 3: looseness in the joints (about 7 mm of contact for 2°).
- Lesson 4: the tilt estimate's own error.
- Lesson 5: servo zeros set by eye.
- Lesson 6: the lift itself disturbs the tilt by 4° to 10°, on a robot that rocks freely.

For each, estimate how many millimetres of contact error it could cause. Compare the total with the margins in the table.

## Activity 3: read a real summary (15 minutes)

Open `analysis/results_bal_Bd48/gait_summary.txt`. Find:

1. the margins at lift-off and at touch-down;
2. the range of the standing foot's contact from the lift to the end of the loading;
3. the lowest clearance of the swinging tab over the standing tab;
4. the peak joint speed, and the servo's range.

One margin is negative. The summary says why that is allowed. Do you agree?

## Exercises

1. Why can the tab not simply be made longer?
2. The team went from 51 mm to 48 mm steps. On the robot the foot tabs still cleared and the robot needed much less forward lean to lift a leg. What did it cost?
3. A slower lift (1.5 s instead of 0.78 s) cuts the planned peak joint acceleration from about 11,200 to about 6,500 °/s². Which of the four items in Activity 2 would that help, and which would it not?
4. A classmate says: "The simulation walks, so the design is fine." Give two reasons from this module to check further before believing it.

## Take-away

A gait is a geometry problem with a margin. On this robot the margin is a few millimetres, and the honest design question is not "does the plan balance" but "how wrong can the robot be and still balance".
