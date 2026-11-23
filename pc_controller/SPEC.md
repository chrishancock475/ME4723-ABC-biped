# Biped PC Controller: Specification (v0.3)

> Status: **built (v1)**, 2026-11-14.
> - The MATLAB app, and the firmware link in both walker sketches, are implemented.
> - The app passes 28 acceptance checks against the simulated robot.
> - Not yet tested with the real robot over Bluetooth. Back up is still the stretch goal.
> - Items marked **[FIRMWARE]** are done in the firmware.
> v0.3: Back up is a stretch goal; battery voltage is shown; the keep-alive is slower (1 s, with a 3 s timeout).

## 1. Purpose

A program on the team's Windows PC that connects to the Team ABC biped over Bluetooth and controls it with a few simple commands: **walk**, **stop**, **back up**, **unlock**, **set home position**. It also shows enough status to operate the robot safely.

## 2. System context (fixed by the robot as built)

| Item | Value |
|---|---|
| Robot controller | Arduino Nano 33 IoT on the Nano Motor Carrier, firmware `firmware/biped_walker` (LQR) or `firmware/biped_walker_pid` |
| Radio | **Built-in Bluetooth LE** (u-blox NINA-W102), checked by `firmware/test_bluetooth` |
| PC | Windows 11, MediaTek Bluetooth adapter, **MATLAB R2024a** |
| Existing robot commands (USB serial / Serial1) | `w` walk, `s` stop and stand, `b` balance in place, `h` hold the pose with balance off, `x` limp (emergency), `r` reset after a fall, `t` telemetry, `i` status |

## 3. Decisions made

| Topic | Decision |
|---|---|
| Platform | **MATLAB app**: one `uifigure` window, using MATLAB's built-in `ble` functions. No add-on toolboxes; runs in MATLAB R2024a (teammates need MATLAB) |
| Link | **Built-in BLE**, Nordic UART Service (the same as `test_bluetooth`). Robot name `ABC-Biped` |
| Unlock | **Safety arm.** The robot starts **LOCKED** and refuses motion commands while locked. The PC's Unlock arms it. It locks again automatically after a fall, a lost link, an emergency stop, or the Lock button |
| Set home position | **Go to home pose.** The robot moves (balancing) to its standing pose, both feet down at the start of double support, and holds it. Only allowed while standing still |

## 4. Commands

| Button (keyboard key) | What the robot does | Allowed when | Firmware |
|---|---|---|---|
| **Unlock** (U) | Arms motion commands; starts balancing in place | Locked, upright, link up | New `u` [FIRMWARE] |
| **Lock** (L) | Finishes the step if walking, stands, then refuses motion | Any | New `l` [FIRMWARE] |
| **Walk** (W / ↑) | Walks forward until told otherwise | Unlocked, standing | `w`: exists |
| **Stop** (S / Space) | Finishes the current step, stands still, keeps balancing | Unlocked | `s`: exists |
| **Back up** (B / ↓): **stretch goal**, hidden in v1 | Walks backward until Stop | Unlocked, standing | **New gait [FIRMWARE + simulation]**, see 7.1 |
| **Home** (H) | Goes to the standing home pose and holds it | Unlocked, standing still | New `home` [FIRMWARE] |
| **E-STOP** (Esc), always visible, red | Servos limp immediately; robot becomes locked | Always | `x`: exists (+ lock) |
| **Reset** (R) | After a fall or E-stop: servos back on in the home pose, still locked | Fallen / limp | `r`: exists |

**Interface rules:**
- Buttons that aren't allowed in the current state are greyed out.
- The robot also refuses them and says why, so the robot is the authority, not the PC.

## 5. Behaviour

**Connection:**
- Scan for `ABC-Biped`, connect, show connected or disconnected.
- Reconnect automatically.
- A "Connect" button for manual control.

**Keep-alive:**
- The PC sends `k` every **1.0 s** while connected. Any other command also counts as a keep-alive.
- **[FIRMWARE]** If the robot hears nothing for **3.0 s** while unlocked, it stops (finishes the step), stands and locks.
- 3 s tolerates short Bluetooth hiccups. The cost is that a robot that has lost the link can walk for up to about 3 s plus one step (roughly 150 mm) before stopping.
- **E-STOP doesn't rely on the keep-alive:** it is sent immediately.

**Replies:**
- The robot answers every command: `ok <cmd>` or `err <cmd> <reason>` (for example `err w locked`, `err w fallen`).
- The app shows the last reply.
- If no reply arrives within 0.5 s, the app shows "no reply".

**Status display:**
- link (connected, signal strength);
- robot state (LOCKED / STANDING / WALKING / BACKING / STOPPING / FALLEN / LIMP);
- torso pitch and roll (live numbers plus a 10 s strip chart);
- **battery voltage** (measured by the Motor Carrier **[FIRMWARE]**), with a warning colour below **3.5 V** for the single 18650 cell (about 3.6 V is the healthy minimum under load);
- the last command and its reply.

**Logging:** every session writes a CSV log with timestamps, commands, replies and telemetry to `pc_controller/logs/`.

## 6. Protocol (BLE Nordic UART, text lines ending in `\n`)

| From | Format | Notes |
|---|---|---|
| PC → robot | single-letter commands as in section 4, plus `k` (keep-alive), `home`, `i` (status) | The same letters still work on USB serial |
| Robot → PC | `ok <cmd>`, `err <cmd> <reason>` | Reply to every command |
| Robot → PC | `T<state letter><locked>,<pitch×10>,<roll×10>,<battery V×100 or -1>` at 10 Hz, for example `TL1,74,-4,395` | One BLE packet (≤ 20 bytes). State letters: L LOCKED, S STANDING, A STARTING, W WALKING, P STOPPING, H HOMING, F FALLEN, X LIMP, C CAL, O HOLD |
| Robot → PC | `ev fallen`, `ev locked <why>`, `ev home_done` | Events |

**Link rules (from the hardware test, 2026-11-14):**
- **Robot sending:** the robot sends at most one packet per 70 ms, and telemetry only when no reply is waiting.
- **PC sending:** the PC spaces its writes at least 40 ms apart.
- **Why:** closer packets were lost.

## 7. Work items besides the PC app

### 7.1 Back up (walking backward) **[FIRMWARE + simulation]**

The robot has no backward gait. Running the forward gait in reverse is not guaranteed to balance, so:
- design a backward gait;
- check it in `analysis/physics_tipover_sim.m` (start, walk backward, stop) on the rev D / short-leg design;
- export it into the firmware gait tables.

**Decided: stretch goal.**
- v1 ships without Back up. The button and the `back` command are hidden or refused (`err back not available`).
- The app and protocol keep a place for it, so adding it later only needs the gait and a firmware update.

### 7.2 Firmware changes **[FIRMWARE]**

- BLE Nordic UART command channel in `biped_walker` (and `biped_walker_pid`).
- Lock / unlock state; boot locked.
- Keep-alive timeout.
- `home` command.
- `ok` / `err` replies.
- The short telemetry line, including the battery voltage read from the Motor Carrier.

## 8. Out of scope (v1)

- Steering or turning, speed control, joystick or gamepad.
- Tuning gains from the PC (still done over USB serial).
- Running on a phone, or without MATLAB.

## 9. Acceptance tests

1. The app finds and connects to `ABC-Biped` within 10 s and shows the link state correctly; it reconnects after the robot is power-cycled.
2. After power-up the robot is LOCKED. Walk, Back up and Home are refused, both greyed out in the app and with `err ... locked` from the robot.
3. Unlock → Walk → Stop → Home each produce the right robot action and an `ok` reply.
4. E-STOP makes the servos go limp within 0.2 s from any state, and the robot shows LOCKED / LIMP.
5. Turning off the PC's Bluetooth while walking makes the robot stop and lock within 3.0 s plus one step.
8. The battery voltage shown matches a multimeter on the cell within 0.1 V, and turns to the warning colour below 3.5 V.
9. (Stretch) Back up: the robot walks backward and stops on Stop, without falling, on the simulation's test sequence first and then on the robot.
6. A fall (tilt beyond the firmware limit) shows FALLEN; Reset brings it back LOCKED.
7. Every session leaves a readable log file.
