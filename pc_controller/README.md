# pc_controller

A MATLAB app that drives the Team ABC biped over Bluetooth LE: walk, stop, unlock / lock, home, emergency stop. It is built to [SPEC.md](SPEC.md) v0.3.

![controller](controller_screenshot.png)

## Run it

In MATLAB R2024a or later, from this folder:
```matlab
biped_controller            % connect to the robot "ABC-Biped"
biped_controller('sim')     % try it with a simulated robot (no hardware needed)
```

Needs the PC's Bluetooth **on**. If Windows can't connect, pair "ABC-Biped" once in Windows Settings > Bluetooth & devices, then try again.

## Operating the robot

1. **Connect.** Press Connect. The robot powers up **LOCKED**.
2. **Unlock (U).** The robot starts balancing in place.
3. **Move it:**
   - **Walk (W / ↑)** and **Stop (S / Space)**. Stop finishes the current step, then stands.
   - **Home (H)** takes one step if needed, ending in the standing home pose.
4. **Lock (L)** when done.
5. **E-STOP (Esc)** makes the servos go limp instantly, from any state. After an E-stop or a fall, use **Reset (R)**, then **Unlock** again.

Buttons that aren't allowed in the robot's current state are greyed out, and the robot itself also refuses them with a reason (for example `err w locked`).

**Safety behaviour:**
- **Keep-alive:** the app sends a keep-alive every 1 s. If the robot hears nothing for **3 s** while unlocked from the PC, it stops (finishes the step) and **locks**. The same happens immediately if the Bluetooth link drops.
- **Auto-reconnect:** the app reconnects by itself every 3 s.
- **If MATLAB freezes:** a freeze of more than 3 s (for example from heavy plotting) also locks the robot. That's intended.

**Battery:** the battery voltage turns red below **3.5 V**.

**Logs:** every session is logged to `logs/session_<date>_<time>.csv`, with commands, replies and telemetry.

**Back up:** this is a stretch goal. The button is hidden, and the robot answers `err back not_available` until a backward gait exists.

## Tuning and calibration without USB

On the assembled robot the USB port can't be reached, so the control constants and the calibration go over Bluetooth. Press **Tuning...** (top right).

- **The table** lists every control constant on the robot: PID or LQR gains, correction limit, fall detection, IMU filter, gyro scale, servo zeros, IMU axes, battery scale, keep-alive time. Each has a one-line description.
- **Change a value:** type in the *Value* column; it's marked *not sent*. **Send changes** sends them. The robot range-checks each value and confirms it, and the mark clears. Gains can change while balancing. Servo zeros and IMU axes are refused while balancing (lock / hold first).
- **Save on robot** stores all the values in the Nano's flash. They're then used at every start-up instead of `config.h`. The robot must be **locked** and standing still (saving stalls the processor for about 25 ms). The status line says whether the robot's values differ from what's saved.
- **Undo to saved** reloads the saved values. **config.h values** goes back to the compiled-in values (not saved until you press Save).
- **Export config.h...** writes the matching `config.h` lines. **Do this before uploading new firmware over USB**: an upload erases the flash, so the robot goes back to `config.h`.
- **Wiring:** one drop-down per joint (Left hip, Left knee, Right hip, Right knee) picks its servo connector, C1-C4 (= D2-D5). **Apply wiring** sends `map <joint> <connector>` for each joint that changes, then reads the robot's map back. Every joint needs its own connector; the app refuses duplicates. It's refused while balancing; press **Save on robot** to keep it.
- **Center servos** sends every servo to the middle of its travel (1500 us), the pose for fitting the legs fully extended, straight down. It locks the robot. **Leave** goes to the rest pose. If you fit the legs straight at the centre, set `zero0`-`zero3` to 1500 in the table, save, and fine-tune with `cal` / `j`.
- **Servo direction:** the Motors window has a **Reversed** box per servo (firmware `rev_lh` .. `rev_rk`): + and - swap for that joint everywhere. **Save on robot** (Motors or Tuning window) keeps it.
- **Rest (P)** on the main window: stop, balance off, glide into the low-power rest pose (firmware `h`), then lock. Unlock stands it back up (it glides to the walking start pose first). Rest-pose settings: `rest`, `rp_lh` .. `rp_rk`, `rp_t`.
- **Calibration command** sends `cal`, `j <joint> <us>`, `q <joint> <deg>`, `p`, `o`, `g`, `h`. Their printout appears in the window's log. After `cal`/`j` (servo zeros) or `o` (IMU orientation), press **Read from robot**, then **Save on robot**.

Any terminal that talks to the Nordic UART Service (for example nRF Connect on a phone) can use the same commands: `plist`, `pget <name>`, `pset <name> <value>`, `psave`, `pload`, `pdef`, and `reboot` (robot locked).

**Tested on the real board over Bluetooth (2026-11-15, LQR walker, no servos):** `tests/test_tuning_hw.m` passes 19 of 19 checks (`tests/tuning_hw_results.txt`). All 28 values are read in 2.4 s with nothing lost. Changes, range checks and the locked-only rules work, and after `reboot` the robot starts with the saved values. Calibration printout (`cal`, `p`) arrives over Bluetooth. The board was left with the `config.h` values saved. On the first run one `pget` check failed (the reply didn't arrive within the check); it passed on the rerun and in three separate tries, so it was most likely a lost Bluetooth packet. The Tuning window itself has only been tested against the simulated robot.

**Wiring and centring on the real board (2026-11-15, LQR walker):** `tests/test_wiring_hw.m` passes 14 of 14 checks (`tests/wiring_hw_results.txt`). `map` shows and swaps connectors, including the written-out labels like `map right knee 2`. Bad joints or connectors, `pset con_*`, and `map` while balancing are all refused. A saved map survives a reboot. `center` puts the robot in CAL, locked, and `h` returns it to LOCKED. The board was left with the `config.h` wiring and values saved. Not checked: the servo pulses themselves (no servos or scope on the pins), and the app's Wiring drop-downs on hardware (they're tested against the simulated robot).

## Tests tab and Servo zeros tab (2026-11-29)

The main window has seven tabs: **Drive** (the buttons and the tilt chart), **Tests**, **Servo zeros**, **Robot view**, **Recorder**, **Trial log** and **Walk sequence** (the last four are described further down). The **E-STOP** button in the top bar and the Esc key work on every tab; the other drive keys (U, L, W, S, H, R, P) work on the Drive tab only, because the other tabs have text boxes.

### Tests

The list on the left holds the robot tests (`+biped/testList.m`; each is a Python script in `tests/`). Pick one to see how the robot must be set up, what happens and what the beeps mean. **Options** shows the script's options; change the numbers if you need to. **Run test** asks once, then:

- the app **disconnects**, because the script uses the robot's one Bluetooth connection;
- the script's output appears in the box as it runs, and is saved to `logs/test_<date>_<time>.txt`;
- when the script ends the app connects again.

**Stop + E-STOP** stops the script, reconnects and sends E-STOP. That takes a few seconds, so for the tests on the floor be ready to catch the robot; the scripts stop by themselves on a large tilt.

The tests need Python 3 with `bleak` and `numpy` (`py -3 -m pip install bleak numpy`). They do not run against the simulated robot.

| Group | Tests |
|---|---|
| Servo shake | Measure now; which servo; bring it on, then settle (the one-foot stand, then the automatic settle); the settle moves lying down; pulse rate; 5 V off and on |
| Standing and balance | One-foot lean; tip test; stand test; rocking test; hip offset for a level stance; balance signs; balance response while tilted by hand; first walk |

**Quick checks** (the row at the bottom) are single commands over the app's own connection; the answer appears in the log: shake meter (`wig ?`), settle lying or held (`wig`), settle standing (`wig s`), automatic settle on / off (`wig auto 5` / `wig auto 0`), gyro calibration (`g`), version, loop timing. They need the firmware of 2026-11-29 or later.

Not on the tab: the camera tests (`straighten_leg.py`, `neutral_offsets.py`, the `smv_*` set), which need stickers and a webcam set up side-on, and the app's own MATLAB checks (`test_controller.m`, `test_hardware.m` ...). To add a test, add a row to `+biped/testList.m`.

### Servo zeros: which position is straight down

The zero of a joint is the servo pulse at which that part of the leg hangs straight down. To set them:

1. Hang the robot up or hold it in the air. Press **Read from robot**.
2. **Left leg straight**: the robot goes to the calibration pose with the left hip and knee at 0 (the right thigh goes 15° back, because the foot tabs collide when both hips are at 0).
3. Nudge the **left hip** and **left knee** with the four buttons (1° or 0.2° back or forward) until thigh and shin are in one line, pointing straight down. *Set [us]* takes a typed pulse width instead (11.1 us is 1°).
4. **Right leg straight**, and the same for the right hip and knee.
5. **Rest pose** leaves the calibration pose.
6. **Save for firmware** writes `pc_controller/zeros_for_firmware.txt` (the `config.h` line, the change per joint, the date and the robot's firmware version) and copies a one-line request to the clipboard.

The zeros change on the robot at once (`pset zero0` .. `zero3`) but are **lost when the robot restarts**. They become permanent when they are in the firmware: ask Claude to "upload the firmware with the zeros from the app", which puts the line from `zeros_for_firmware.txt` into `firmware/biped_walker/config.h`, builds and uploads. (**Save on robot** in the Tuning window is not used for this: `psave` has hung the Nano.) The *From config.h* column shows how far each zero is from the value in `config.h`; **Back to config.h** undoes the changes.

## Robot view tab (2026-12-02)

A fourth tab, **Robot view**, draws the robot in 2D (side view and front view) from the telemetry: the IMU's pitch and roll and the four commanded joint angles.

- **Joint angles:** the firmware's joint stream (`tq` toggles it; `Q<ms>,<qLh x10>,<qLk x10>,<qRh x10>,<qRk x10>,<gait>` lines at the telemetry rate). The app sends `tq` when the tab is opened and no `Q` line has come for 1 s, and again when the tab is left and the lines still come; at most one `tq` every 2 s. Without `Q` lines the legs are drawn in the rest pose and the text says so.
- **Kinematics:** `biped.RobotView.solve(pitch, roll, q)`, the same forward kinematics as `analysis/foot_contact_fk.py` (thigh 100, shin 100, sole R 200 centred 200 mm up the shin line; the hip of the lifted side lower by 60 mm x sin(roll)). The lower foot stands; the other foot's height above the floor is its clearance, on the ground under 3 mm.
- **Checked:** `tests/screenshot_view.m` compares `solve` with the Python script on a robot recording (largest difference 0.01 mm before 2026-12-03; 0.8 mm at a lifted foot's corner since the sole's zero point was moved 1.68 mm, see the teaching tabs below), runs the tab with the simulated robot (the stream starts on opening the tab and stops on leaving it) and writes `tabs_view.png`. The method was checked against the simulation's true foot loads (95 to 99 % agreement; it calls a touch-down late, not early). **Not yet tried with the real robot connected.**
- **Limits:** commanded angles and rigid links, no joint play; the 60 mm roll lever is fitted to the simulation.

## Teaching tabs: gait plan, sandbox, Recorder, Trial log (2026-12-03)

Added for the curriculum (`docs/curriculum`, `docs/site_slides/curriculum.html`). None of them adds a motion command: the plan player and the sandbox send nothing, the Recorder sends only `bb` and `bb get` (the robot answers those only while locked), the Trial log sends nothing. Lock, the 3 s keep-alive and E-STOP are unchanged.

- **Robot view, foot tabs and margins.** Each sole's tab is drawn in black, and the text gives the contact's distance to the tab's rear and front ends. On one foot and off the tab the text turns red. A drop-down switches between the shins on the robot (tab -22.9 .. +18.7 mm) and 105-L / 111-B (tab 4 mm toward the heel).
- **The contact's zero point (found while checking this).** The contact is now given in the gait planner's own coordinate, the one the tab ends are quoted in: `-200 mm x (hip + knee - pitch) - 1.68 mm`. The 1.68 mm is the 0.48 deg between the CAD shin line and the sole's centre line (`q2cad` in `physics_tipover_sim.m`). `analysis/foot_contact_fk.py`, `tests/first_walk.py --contact-target` and the firmware's `cc` loop leave it out, so their contact numbers are 1.7 mm toe-ward of the tab's numbers.
- **Robot view, Gait plan.** Plays a `viewer_data.json` of `analysis/make_balanced_gait.m` (Bd48 by default) at real, 1/2, 1/4 or 1/10 speed, with a slider for the time. The standing foot is the one the plan names. Check: the smallest margin over the one-foot part reads 2.4 mm at -20.4 mm, as the planner's summary.
- **Robot view, Sandbox.** Six spinners (pitch, roll, four joints) and an inverse-kinematics box (`biped.RobotView.ik`, the same as `docs/curriculum/matlab/leg_ik.m`). Drawing only: it does not move the robot.
- **Recorder tab** (`+biped/RecorderTab.m`). Fetches the firmware's flight recorder (256 samples at 100 Hz, `Blackbox.h`) over the app's own link, asks again for lost samples, plots tilt, tilt rate, joint angles and balance corrections, and shows the frequencies in a chosen signal with the strongest one above 1 Hz marked. Every fetch is saved as `logs/bb_<date>_<time>.csv`, the same columns as `tests/bb_fetch.py`; **Open file** reads those and the `tests/logs_cam/*_bb.csv` files.
- **Trial log tab** (`+biped/TrialLogTab.m`). One row per trial in `logs/trial_log.csv`: what is tested, the prediction, the outcome picked from a list by the person who watched, a "hand touched the robot" box, the video file, notes. The app adds the time, the program on the robot, battery, tilt and the constants changed from the app this session (not those a test script changed). The count is "n of m hands-off"; touched runs never count as a success.
- **Checked:** `tests/test_teaching.m`, 39 checks against the simulated robot, 39 pass (`tests/test_teaching_results.txt`). The simulated robot's recording is made up (a 0.7 Hz rock and a 5.45 Hz shake). **Not yet tried with the real robot connected**: the Recorder's download in particular has only met the simulated robot and the line format (checked against `bb_fetch.py`).
- **Not built:** a live plot of chosen channels beyond the Drive tab's tilt chart, the capture point in the Robot view, moving the real robot from the sandbox, and a student mode that hides the firmware update and the dangerous constants.

## Walk sequence tab: the walking trial as editable text, with a log of every run (2026-12-03)

`+biped/WalkSeqTab.m`. The walking trial (unlock, lean, step, halt, move on, step again) used to live in `tests/first_walk.py` and its command-line options. This tab holds it as plain text, one command a line, that anyone can edit and run from the app.

- **The sequence** is on the left. Lines are robot commands (`u`, `w`, `s`, `f`, `l`, `pset <name> <value>`, ...) or the tab's own words: `stage`, `wait`, `wait_state`, `wait_still`, `wait_lift`, `ramp`, `autotrim`, `contact`, `lean_if_back`, `after_walk`, `on_lift`, `repeat ... end`, `reboot`, `camera`, `recorder`, `beep`. `#` starts a comment. The full list with the arguments is at the top of `WalkSeqTab.m`. **Check** reads the text for mistakes without running it. **Open / Save as** use `pc_controller/sequences/`; `two_step.txt` is the two-step trial and `right_leg_hold.txt` a one-leg hold measurement.
- **Run it once / Repeat it**: Repeat runs the whole sequence again after each run that completed, as many times as the number beside it. A failed run ends the repeats. Inside a sequence, `repeat <n> ... end` repeats the lines between.
- **Stop sequence (lock)** ends the sequence and locks the robot where it is. **E-STOP** and Esc work as on every tab.
- **Every run writes a folder** `logs/walkseq_<date>_<time>/`: `sequence.txt` (the text as it ran), `run_log.txt` (every line started, sent and received, with the time), `telemetry.csv` (state, tilt and battery ten times a second, with the line and the stage being run), `recorder.csv` (the flight recorder, fetched by itself after a fall) and `summary.txt`. With a `camera` line the film is there too (`video.mp4`).
- **Where it failed**: a run ends as FAILED when the robot reports a fall, the tilt passes 45 deg (E-STOP is sent), the robot locks itself, a command is refused or not answered, a wait runs out or the link is lost. The status line, the log and `summary.txt` then name the line, the stage (the last `stage` line), the seconds since the last `w` and which way it went, for example: `FAILED: the robot fell sideways (roll +14 deg first) at line 58 `wait 1.0` (stage: step 2 ...), 2.1 s into the stage, 2.1 s after the last w`. One exception: a gyro calibration (`g`) refused because the robot moved is asked again after 3 s, up to 4 tries, before the run fails.
- **What the app cannot know** is whether a hand touched the robot: add the run to the Trial log tab with what you saw.
- The firmware's safety is unchanged: the robot still boots locked, locks after 3 s without the keep-alive (the app keeps sending it during a run) and refuses what is not allowed; a refusal fails the run.
- A run can also be asked for from outside the app: a file `logs/walkseq_request.txt` (`file=<sequence file>` and / or `runs=<n>`) starts one, and `logs/walkseq_status.txt` says what the tab is doing. This is how Claude starts runs in the open app once the operator has said the robot is ready.
- The settings a sequence changes with `pset` stay on the robot until it restarts; the shipped sequences start with `reboot` and end by putting the firmware's own values back.
- Checked against the simulated robot by `tests/test_walkseq.m` (23 checks). On the real robot: see `docs/claude_notes/abc-biped-cad-state.md`.
- **Firmware step sequencer (2026-12-04, `docs/PLAN_continuous_walking.html`):** `w N` (firmware built 2026-12-04 or later) takes N steps without the PC. `wait_event <text> <timeout>` waits for a robot line, e.g. `wait_event ev seq done 120`. The firmware's `ev seq step <n> <L|R>` counts as a `w` for the failure report, and `ev seq fail ...` fails the run. The `contact` word now changes the knee trim by at most 0.6° a round (`maxstep`, was unlimited).
- **The plan's sequences** in `sequences/`: `phase0_hold_right_held.txt` and `phase0_hold_left_held.txt` (one-leg holds on each leg, robot held by hand; the left one switches the robot to left foot ahead with `x`, `pset start_r 0`, `r`, robot in the air), `phase2_stop_and_go.txt` (`w 2` with the contact hold). Compare holds with `python tests/hold_report.py <recorder.csv> ...`.

## Updating the robot's firmware over Bluetooth

New program code goes over Bluetooth too, so the robot never needs USB once it's assembled. This needs the 2026-11-17 firmware or later (with `Ota.h`); it has to go on **once over USB**.

1. Connect, open **Tuning...**, press **Update firmware...**.
2. Pick a sketch file (`firmware\biped_walker\biped_walker.ino`, or the PID one). The app compiles it with `arduino-cli`. You can also pick a ready-made `.bin`: in the Arduino IDE use *Sketch > Export Compiled Binary*, or run `arduino-cli compile --fqbn arduino:samd:nano_33_iot --output-dir build firmware\biped_walker`.
3. Confirm. **Lay the robot down or hold it:** the servos go limp while the program is rewritten.
4. The app:
   - locks the robot;
   - compresses the program (about 125 KB to 100 KB) and sends it in checked pieces;
   - has the robot check it;
   - has the robot install it and restart, then reconnects and checks with `ver` that the new program is running.

**Safety:**
- **A bad transfer is refused and the old program keeps running.** This covers a dropped link, a corrupted piece, a file that isn't a program, or one that's too big.
- **Saved control constants are kept.** They now live in the last 2 flash rows, outside the program. A USB upload still erases them.
- **If power fails while the program is being written, USB brings the board back.** The board then stays in its bootloader (the LED pulses), which is never touched. Double-tap reset and upload over USB. Keep the battery charged before an update.
- **Size limit:** programs up to about 139 KB. The LQR walker is 125 KB and the PID walker 117 KB. The robot answers `err ota too_big` above that.

From any Bluetooth terminal: `ver` prints the running program's name, size, CRC-32 and build time. `ota` prints the update state. The transfer itself needs the app or `biped.ControllerApp.updateFirmware(file)`.

## Files

| File | What it is |
|---|---|
| `biped_controller.m` | Start-up function |
| `+biped/lzssPack.m`, `lzssUnpack.m`, `crc32.m`, `buildFirmware.m` | Firmware update: compressor (and its reference decoder), checksum, compiling a sketch |
| `tests/test_ota_hw.m` | Firmware update on the real board (A to B to A, a corrupted transfer, saved values kept) |
| `+biped/ControllerApp.m` | The window: buttons, keys, status, tilt chart, log |
| `+biped/BleLink.m` | Bluetooth LE link (Nordic UART Service), MATLAB's built-in `ble` |
| `+biped/SimLink.m` | Simulated robot with the same protocol and rules as the firmware |
| `+biped/RobotView.m` | Robot view tab: forward kinematics (`solve`) and the 2D drawing |
| `tests/screenshot_view.m` | Robot view: kinematics check against `analysis/foot_contact_fk.py`, and the tab's picture |
| `+biped/RecorderTab.m` | Recorder tab: the flight recorder fetched, decoded, plotted; its frequencies |
| `+biped/TrialLogTab.m` | Trial log tab: one row per trial, outcome picked by hand, counts |
| `tests/test_teaching.m`, `tests/screenshot_teaching.m` | Checks and pictures of the plan player, sandbox, Recorder and Trial log |
| `+biped/WalkSeqTab.m`, `sequences/*.txt` | Walk sequence tab: the walking trial as editable text, run from the app, with a log folder per run |
| `tests/test_walkseq.m` | Checks of the Walk sequence tab against the simulated robot |
| `+biped/testList.m` | The tests offered on the Tests tab: name, script, default options, set-up, description |
| `zeros_for_firmware.txt` | Written by the Servo zeros tab: the `SERVO_ZERO_US` line for `config.h` (appears after the first Save for firmware) |
| `+biped/paramInfo.m`, `+biped/configLines.m` | Tuning window: descriptions of the constants, and the `config.h` export |
| `tests/test_controller.m` | Acceptance checks against the simulated robot (`tests/test_results.txt`) |

## Robot side

The firmware is `../firmware/biped_walker` (LQR) or `../firmware/biped_walker_pid`, with `Remote.h`. The settings are in `config.h`:
- `USE_BLE`, `BLE_NAME`;
- `KEEPALIVE_TIMEOUT_MS` (3000);
- `BLE_TELE_MS` (100);
- `BATT_RAW_PER_V` (236).

**Calibration:** check the battery voltage reading against a multimeter (acceptance test 8) and adjust `BATT_RAW_PER_V` if needed.

**Protocol:** text lines over the Nordic UART Service.
- **PC → robot:** `u` `l` `w` `s` `home` `x` `r` `k` `i` (and `back`); tuning `plist` `pget` `pset` `psave` `pload` `pdef`; calibration `cal` `j` `q` `p` `o` `g`.
- **Robot → PC:**
  - replies `ok <cmd>` / `err <cmd> <reason>`;
  - events `ev fallen`, `ev locked <why>`, `ev home_done`;
  - control constants `pv <name> <value>` (one packet each), end of a list `pend <count> <saved|unsaved>`;
  - the printout of calibration / tuning commands sent from the PC;
  - telemetry `T,<ms>,<state>,<locked>,<pitch>,<roll>,<battery V>` at 10 Hz.

## Tested with the real robot over Bluetooth (2026-11-14)

`tests/test_hardware.m` drives the app against the real board (LQR walker firmware, no servos fitted): **18 of 19 checks pass** (`tests/hardware_results.txt`).

**What works:**
- **Telemetry:** 10 Hz, parsed correctly.
- **Startup state:** the robot reports LOCKED after power-up.
- **Refusals:** Walk, Home and Unlock are refused, with the right reasons.
- **Round trip:** commands round-trip in about 0.2 s.
- **Bursts:** four back-to-back commands all get their replies, whole and in order.
- **E-STOP:** acknowledged in about 0.15 s, and the robot goes LIMP. Reset then returns it to LOCKED.
- **Reconnect:** the app reconnects by itself in about 4 s.

**The one fail:**
- **First connection takes about 16 s** (spec 10 s): a 6 s scan plus about 10 s for the Windows Bluetooth handshake.
- **Windows drops a new connection:** a fresh connection is dropped by Windows once or twice in the first couple of seconds, and the app reconnects by itself.
- **Possible fix:** pairing "ABC-Biped" in Windows Bluetooth settings may make this faster (not tried).

**Bugs the hardware test found, now fixed:**
- **Lost packets:** only the first 20-byte packet of a line arrived. Lines sent back to back also lost packets. The robot now queues packets at least 70 ms apart, uses a one-packet telemetry format, and sends telemetry only when no reply is waiting.
- **Overwritten commands:** a command written within about 12 ms of another one was overwritten on the robot. The robot now captures every write as it arrives, and the app spaces writes 40 ms apart and skips the keep-alive after any other command.
- **False link loss:** "link lost" fired right after connecting. The app now ignores the first 2 s and needs two misses in a row.
- **Disconnect race:** the app could send while disconnecting. It now marks itself disconnected first.
- **Missing `i` reply:** `i` had no `ok` reply.

**Not tested on hardware yet:**
- **Robot-side locking:** the keep-alive timeout and lock-on-link-loss. The robot can't be unlocked until its IMU orientation is calibrated (`o`), which needs the robot assembled.
- **Motion commands, and the battery reading on a real battery.**

## What has been checked, and what hasn't

- **The app:** `tests/test_controller.m` passes all 28 checks against the simulated robot.
  - The spec's acceptance tests 1–7.
  - The low-battery warning.
  - "no reply" detection.
  - The E-STOP is visible and works from the Esc key.
  - The real Bluetooth link with no robot or radio fails cleanly.
- **The firmware** compiles with the link (LQR 42% flash, PID 39%).
- **Not tested with the real robot over Bluetooth.**
  - Check the Bluetooth reaction time and the 200 Hz control loop's overrun counter (`i`) on the robot.
  - Check the battery reading against a multimeter.
