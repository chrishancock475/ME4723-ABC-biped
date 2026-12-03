# Biped controller: guide for teammates

How to drive the Team ABC biped from your own PC over Bluetooth. Last updated 2026-11-23.

## 1. What you need

- **Windows 10 or 11** with **Bluetooth turned on**.
- **MATLAB R2019b or later**. We use R2024a. No extra toolboxes: Bluetooth support is built into base MATLAB.
- The **`pc_controller`** folder (from the zip).
- You don't need Arduino or any firmware tools. The robot already has its firmware, and this app only sends it commands.

**Only one PC can be connected to the robot at a time.** If someone else is connected, ask them to press **Disconnect** first.

## 2. Start the app

1. Unzip `pc_controller` anywhere.
2. In MATLAB, change into the `pc_controller` folder.
3. Type one of these in the Command Window:

```matlab
biped_controller          % the real robot ("ABC-Biped")
biped_controller('sim')   % a simulated robot: practise with no hardware
```

**Practise with `'sim'` first.** It behaves like the real robot, refusals and all.

## 3. Connect

1. Switch the robot on with the **battery connected**. **Keep it still for 2 s**, while it measures its gyro.
2. Press **Connect**. The first connection takes **about 20 s**; Windows may drop it once and the app reconnects by itself.
3. The top bar shows **CONNECTED** and the battery voltage. The robot always starts **LOCKED**.

If it won't connect, pair "ABC-Biped" once in *Windows Settings > Bluetooth & devices*, then try again.

## 4. Main window

| Button | Key | What it does |
|---|---|---|
| **Unlock** | U | Starts balancing in place. Needed before any motion. |
| **Walk** | W / ↑ | Walks forward. |
| **Stop** | S / Space | Finishes the current step, then stands. Always allowed. |
| **Home** | H | Takes one step if needed, ending in the home standing pose. |
| **Lock** | L | Stops accepting motion commands. Do this when you're done. |
| **E-STOP** | **Esc** | **Servos go limp instantly**, from any state. |
| **Rest** | P | Stops, turns balance off and glides into the low-power **rest pose** (servos still holding), then locks. Use it whenever the robot stands around. **Unlock** stands it back up. |
| **Reset** | R | After an E-STOP or a fall: back to the locked rest pose. Then Unlock again. |

- **Greyed-out buttons** aren't allowed in the robot's current state.
- **Refusals:** the robot also refuses with a reason, shown as *last reply*, for example `err w locked`.
- **Display:** the chart shows torso pitch and roll for the last 10 s. The battery turns **red below 3.5 V**: stop and charge.

### Safety rules (please read)

- **Keep a hand near Esc** whenever the robot is unlocked.
- **The robot locks itself** if it hears nothing from the PC for **3 s**: a dropped link, MATLAB freezing, or the app closing. It finishes its step, then stands locked.
- **Fall detection:** a fall (large tilt) locks it, and the state shows **FALLEN**. Stand it up, press **Reset**, then **Unlock**.
- **Lay the robot down or hold it** before a firmware update or anything that makes the servos go limp.

## 5. Motors window (Motors... button)

Moves each servo by hand. Use it for checks and leg fitting, **not** while walking.

- **Each row:** one servo, with its connector, a **slider** and box for the angle (−85° to +85° from the middle of its travel), and a **Home** button that sends it to the middle (0°).
- **Limp until touched:** a servo stays limp until you move or home it.
- **Direction (Reversed):** + should swing the joint **forward** (hip: thigh forward; knee: shin forward). If a servo goes the other way, tick its **Reversed** box: + and − swap for that servo everywhere (walking, standing and the slider). Then press **Save on robot** in this window so it is kept after a restart.
- **Home all:** sends every servo to the middle. **Leave (rest pose)** powers every servo again and goes to the rest pose.
- **Locking:** the robot locks while you use this window. Press **Leave** before unlocking to walk.

**The angles are raw motor angles. Joint limits are not applied**, so watch that a leg doesn't hit the chassis at large angles.

## 6. Tuning window (Tuning... button)

The robot's control settings, changed over Bluetooth.

- **To change a value:** type it in the *Value* column, press **Send changes**, then press **Save on robot** to keep it after a restart. Saving needs the robot **locked** and still.
- **Undoing changes:** **Undo to saved** goes back to the saved values. **config.h values** goes back to the firmware defaults.
- **`k_set` picks the balance controller:**
  - **0** = main (LQR 3.75), the default;
  - **1** = backup (LQR 4.0).

  Change it only while the robot isn't balancing. If the robot wobbles or reacts badly on `k_set` 0, try 1.
- **Wiring:** one drop-down per joint sets which servo header (C1–C4) it's plugged into. Press **Apply wiring**, then **Save on robot**. The Motors window is the easy way to see which motor is which.
- **Center all / Leave:** every servo to the middle of its travel, and back to the rest pose.
- **Calibration command** box: sends commands like `o`, `g`, `cal`. Their printout appears in the window's log.
- **Update firmware...:** for the person who maintains the firmware. It needs `arduino-cli`, or a ready-built `.bin` file.

### Tests tab

A list of ready-made robot tests (shake, one-foot lean, tip test, stand test and more). Pick one, read the **SET-UP** line and what the beeps mean, then press **Run test**.

- **The app disconnects while a test runs** and connects again when it ends. The test's output appears in the box.
- **Stop + E-STOP** stops the test, reconnects and makes the servos limp. It takes a few seconds: for tests on the floor, be ready to catch the robot.
- **Quick checks** (bottom row) send one command each: the shake meter, the settle moves, the gyro calibration.
- The tests need Python 3 with `bleak` and `numpy` on the PC.

### Servo zeros tab

Sets which servo position is "leg straight down" for each joint.

1. Hang the robot up or hold it. Press **Read from robot**.
2. Press **Left leg straight**, then nudge the left hip and knee (1° or 0.2° at a time) until the leg is straight and points straight down.
3. Press **Right leg straight** and do the same for the right leg.
4. Press **Rest pose**, then **Save for firmware**.

The new zeros work at once but are **lost when the robot is switched off**. **Save for firmware** writes them to `pc_controller/zeros_for_firmware.txt`; ask whoever maintains the firmware (or Claude: "upload the firmware with the zeros from the app") to build them in.

### Robot view tab

A live 2D picture of the robot, worked out from its own sensors: a side view and a front view.

![Robot view tab](tabs_view.png)

- **Tilt** comes from the robot's motion sensor (IMU): pitch tips the side view, roll tips the front view.
- **Legs** come from the joint angles the robot is commanding. The app asks the robot to send them while this tab is open and stops when you leave the tab.
- **Feet:** the lower foot is taken as standing on the floor. For the other foot the picture and the text show how many millimetres it is above the ground; under 3 mm it counts as on the ground. A triangle under the floor line marks where a standing foot touches.
- The last text line says where the joint angles come from. If it says the angles are "not known yet", the legs are drawn in the rest pose and only the tilt is live.

It is a calculation, not a camera: it uses the angles the robot is asking for, not where the legs really are, so loose joints or a robot held in the air will not show. It tends to report a foot landing slightly late, not early.

**Foot tabs.** The black part of each sole is its tab, the only part of the foot under the middle of the robot. On one foot the robot can balance sideways only while it touches the floor on that tab. The text gives the distance from the touching point to the tab's two ends, and turns red when the robot is on one foot and off the tab.

**Three sources** (the drop-down at the top left):

- **Live robot:** as above.
- **Gait plan (playback):** plays a planned step so you can watch where the contact goes. It opens the gait on the robot (`Bd48`); **Open plan...** takes any `viewer_data.json` from `analysis/results_bal_*`. Play, pause, pick a speed, or drag the time slider. Nothing is sent to the robot.
- **Sandbox (set by hand):** set the tilt and the four joint angles with the arrows and see where the feet go. The inverse-kinematics box does the opposite: type where a foot should be and it works out the angles. Nothing is sent to the robot.

![Gait plan in the Robot view](tabs_view_plan.png)

### Recorder tab

The robot records the last 2.5 seconds of its own balancing, 100 times a second: far more detail than the 10 readings a second on the Drive tab.

![Recorder tab](tabs_recorder.png)

1. Let the robot balance (Unlock). The recording stops half a second after it stops balancing.
2. Press **Rest** (the robot must be locked to send it).
3. Press **Get from robot**. It takes about 20 seconds. Do this before the next Unlock, which clears the recording.

The plots show the tilt, how fast it changes, the joint angles and the balance corrections. The top right plot shows which frequencies are in the signal you pick: a tall peak means something is swinging at that rate (the knee shake of November was at 5.45 Hz). Every recording is saved in `pc_controller/logs`; **Open file...** shows an older one.

### Trial log tab

One row for every trial on the robot, filled in by the person who watched.

![Trial log tab](tabs_trials.png)

- Write what you are testing, in the same words for every trial of that test, and your prediction **before** the run.
- After the run, pick what you **saw** from the list, and tick the box if a hand touched the robot, even lightly.
- The app adds the time, the program on the robot, the battery, the tilt and the constants changed in the app.
- The bold line counts the trials of that test: "2 of 5 succeeded hands-off". A run with a hand on the robot is never counted as a success, and under five trials the app says it is too few to claim anything.


## 7. Before the first walk: IMU orientation calibration (once)

The robot **refuses to Unlock** (`err u imu_not_calibrated`) until it knows which way is forward. **Do this on the fully assembled robot:**

**Easiest: the IMU calibration... button** (main window, top right) opens a step-by-step window with a picture of what to do at each step, a live side view of the torso drawn from the robot's pitch reading, a "seen from above" tilt dot and a green lamp when the robot is still:

1. **Get ready:** Hold (`h`). The robot stays locked.
2. **Gyro bias:** robot on the table, hands off, Measure (`g`, 2 s ring). Skip if it was still at power-up.
3. **Gyro scale (90°):** press Start, then turn the whole robot 90° about a horizontal edge and back, holding it still 1 s at each end: onto its front, onto its side, and on its back then rolled onto its side. The app works out which sensor axis each turn was about (`gt`, one turn at a time) and needs 2 good turns per axis; mixed or short turns are ignored with a reason. **Use new scale** sends `gs_x/y/z` (`pset`). Skip to keep the old scale. This is the same test as `test_imu` `c`, without reflashing.
4. **Upright:** robot standing on the table, as straight as you can by eye, lamp green, Record upright (`o`). It does not have to be exactly level.
5. **Flat on its front:** lay the robot flat on its **front** on a level table (top toward the walking direction), lamp green, Record front down (`o f`). **This is the exact reading** (since 2026-11-29): pitch 0 is exactly 90° from this pose, so nothing may prop the robot up or let it rock.
6. **Check and save:** stand it upright (pitch within 8° of 0: it now shows how the robot really leans), then tip it forward (pitch must go **positive**). Both ticks turn green, then Save (`l`, `psave`), which also keeps the new gyro scale. A negative reading means redo it from Upright.

The sideways (roll) zero still comes from the upright reading, so it is only as good as that pose.

The Gyro scale step needs the walker firmware with the `gt` command (2026-11-25 or later).

By hand instead (Tuning window):

1. Connect, open **Tuning...**.
2. Type `h` in the Calibration command box and press Send.
3. Stand the robot **upright** (by eye is enough). Send `o`.
4. Lay it flat on its **front** on a level table, let it lie still, and send `o f`. (The older way also works: hold the torso exactly level for step 3, tip it forward 20–40° and send `o`.)
5. Press **Read from robot**, then **Save on robot**.
6. **Check:** leaning the torso forward must show **positive pitch** on the main window's chart.

The window is tested against the simulated robot by `tests/test_imu_cal.m` (`test_imu_cal(true)` also saves a picture of each step to `tests/logs_test/`).

**Forward** is the side of the chassis with the engraved part number **"101 H"**. Looking at that label, the USB hole is on your **right**, the robot's left.

## 8. Troubleshooting

| You see | Meaning / fix |
|---|---|
| `err u imu_not_calibrated` | Do the IMU calibration (section 7). |
| `err w locked` | Press **Unlock** first. |
| `err ... balancing_hold_first` | That setting can't change while balancing. Press **Lock** or **Stop** first. |
| Connect hangs or fails | Another PC is connected, the robot is off, or Bluetooth is off. Pair "ABC-Biped" in Windows once. |
| `LOCKED: no keep-alive` | The link dropped or MATLAB stalled for more than 3 s. Reconnect and Unlock. |
| Battery shows `?` or 0.00 V, servos don't move | The battery isn't connected (USB alone doesn't power the servos). |
| One servo shakes (buzzes) while the robot stands still | The robot settles it by itself in the rest pose (the legs spread once). By hand: Tests tab, **Settle (standing)**, or **Settle (lying)** with the robot lying down or held. |
| The tilt reads far off although the robot stands upright | The robot was moved in the first seconds after switch-on. Let it stand still and press **Gyro calibration** on the Tests tab (Unlock also does it). |
| `err u gyro_moving` | The robot moved during the 2 s gyro calibration. Let it stand still and press Unlock again. |
| Servos twitch or buzz | Tell whoever maintains the firmware: the carrier firmware must be **0.3v**. |
| No reply to a command | Usually a lost Bluetooth packet. Send it again. |

Every session is logged to `pc_controller/logs/` (commands, replies, telemetry), which is useful when reporting a problem.

## 9. Good to know

- The servos plug into the **Motor Carrier's SERVO1–4 headers**: left hip, left knee, right hip, right knee by default.
- **Walking hasn't been tested on the real robot yet.** Start slowly: Unlock and watch it balance in place before you press Walk, and keep a hand on Esc.
