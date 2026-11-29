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

The main window has three tabs: **Drive** (the buttons and the tilt chart), **Tests** and **Servo zeros**. The **E-STOP** button in the top bar and the Esc key work on every tab; the other drive keys (U, L, W, S, H, R, P) work on the Drive tab only, because the other tabs have text boxes.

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
