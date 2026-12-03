# Lesson 8: Testing on hardware

**Time:** about 75 minutes. **Needs:** the robot, the app, a phone or webcam. Second lab report.

## What you will be able to do

- Plan a hardware test so that a failure is safe and a success means something.
- Run a standing test and record it properly.
- Say what a result shows and what it does not.

## The ladder

Never go straight to the floor. The team's order, each rung only after the one below works:

1. **In the air.** Robot hung or held, feet clear. Does every joint move the right way and the right amount?
2. **Held.** Feet on the floor, a hand on the chassis. Does a new behaviour push the right way? Does anything buzz or hunt?
3. **Standing, hands off.** Unlock and stand. Do the foot tabs clear each other?
4. **One leg, hands off.**
5. **A step.**

A change that only a simulation has passed starts at rung 1 or 2, whatever the simulation said.

## Rules that came from mistakes

Each of these is in the team's notes with the run that taught it.

- **Start the robot fresh for each trial.** The firmware carried a setting from one run into the next and the next unlock fell forward.
- **Let it stand still for two seconds after switch-on,** so the gyro offset is measured properly (Lesson 4).
- **Start from near upright.** Starts within about 2.5° stood; starts above 3° fell at the unlock.
- **Change one thing at a time.** Two changes at once and a fall teaches nothing.
- **Film every trial, and say whether you touched it.** Twice the data looked like a successful balance while a hand was on the chassis.
- **Keep the settings of every run that worked,** with the firmware version.
- **Read back what you installed.** A firmware build once carried the wrong gait table; only reading the robot's own start-up line caught it.

## Lab: a standing test, done properly (45 minutes)

Roles: an **operator** at the PC, a **watcher** with a hand ready over the robot, a **recorder** filming and taking notes.

### Before

Write down, before touching the robot:

- what you are testing (one sentence);
- what you expect to see if it works, with a number (for example "tilt stays within ±2° for 10 s");
- what you will do if it does not.

### Run

1. Switch the robot on, standing, and leave it still for two seconds. Connect. Note the battery voltage.
2. Note the tilt at rest. If it is more than 2.5° from upright, set the robot down again.
3. Start filming. The watcher steadies the chassis lightly.
4. Press **Unlock**. When it is standing, the watcher lets go and says "hands off".
5. Let it stand for 10 seconds. Then tilt the chassis about 3° forward by hand, let go, and watch it recover. Repeat backward.
6. Press **Rest**, then **Lock**.

Do it three times, switching the robot off and on between runs.

### After

For each run record: battery voltage, rest tilt, largest tilt during the unlock, the tilt range while standing, how it recovered from the push, and whether anyone touched it.

### What to hand in

- Your plan, written before the runs.
- The three sets of readings, and a frame from each video.
- One paragraph: did it meet your prediction? What varied between the three runs? What would you need to do to claim it "stands reliably"?

## Exercises

1. Your robot stood in two runs out of three. Write the sentence you would put in a report. Then write the sentence you would be tempted to put.
2. The team's one-leg balance worked four times in a row one evening. Later the same night, on a new gait, the robot completed a step once and then fell twice from starts that measured the same as the successful one. What does that tell you about how many runs a claim needs?
3. Why does the lab ask for the prediction in writing before the run?
4. The app locks the robot if it hears nothing from the PC for 3 seconds. Give one situation where that saves the robot and one where it would get in your way.

## For the instructor

If the robot falls at the unlock, check in this order: rest tilt above 2.5°, robot moved during the first two seconds after switch-on, battery under 3.5 V, a servo zero changed. The simulated robot (`biped_controller('sim')`) can be used to rehearse the roles and the note-taking, but its numbers are made up.
