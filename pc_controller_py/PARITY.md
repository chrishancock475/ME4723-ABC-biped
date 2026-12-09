# Parity of the Python app with the MATLAB app (`pc_controller/`)

This file is the contract. A row is **done** only when the Python code does it **and** a check in `tests/` passes. One codebase serves the Windows desktop and Android (see `README.md`).

**Status words:**
- **done**: ported, and the checks named in the Test column pass against the simulated robot.
- **done (desktop only)**: as done, but it cannot work on a phone, for the reason given.
- **not possible on Android**: the reason is given, and the desktop status is in the same cell.
- **shown (desktop)**: the screen is drawn by the Toga app on Windows with the simulated robot: `tests/test_ui.py` starts the app, its self-check shows every tab, plays the gait plan, runs a walk sequence and fetches the recorder, and saves a picture of each screen in `tests/ui_shots/`, which a person looked at on 2026-12-04. Its buttons call the tested logic, but were not clicked one by one. **Not seen on a phone.**
- **not started**.

The Android APK builds (2026-12-04, Briefcase 0.4.7, debug, with the Bluetooth permissions in its manifest).

**On a real phone, 2026-12-04:** a Samsung Galaxy SM-S942U on Android 17, driven over USB with `tools/phone.py`, and with the **simulated robot** only. What was seen:
- the app starts with no Python error;
- the top bar shows Connect, E-STOP, the battery and the Simulated robot switch;
- the screen picker lists all 10 screens;
- Connect, Unlock, Walk and E-STOP gave LOCKED, then STANDING, then WALKING, then LIMP;
- Robot view draws the live robot.

The other screens were not opened on the phone.

**With the real robot from the phone, 2026-12-04 01:54–02:00**, the robot held in the hand:
- Connect over Bluetooth at −61 to −73 dBm, after the user allowed "Nearby devices".
- LOCKED at 4.11–4.18 V.
- Telemetry at 9.9 lines/s, one reply per keep-alive, no link loss.
- Unlock: `ok u` came 2.1 s after `u`, and the app had already shown "no reply to u" at 0.5 s; the robot then reported STANDING.
- E-STOP 3.1 s after Unlock: `ev locked emergency stop` came 0.18 s after the tap, then `ok x`, then LIMP and locked.

Three bugs found on the phone and fixed:
- bleak's Java proxies were missing from the APK (`build_gradle_extra_content` in pyproject.toml);
- two connect attempts could run at once (tu P13b);
- this phone delivers every packet twice (tu P3d).

The desktop app has not been tried with the real robot. One known issue on Android: greyed-out (disabled) buttons look the same as active ones. The robot still refuses what is not allowed, so a press does no harm. The MATLAB app's own robot results (README "Tested with the real robot") do not carry over.

Last full comparison with `pc_controller/+biped/` and `pc_controller/sequences/`: **2026-12-04**. That was the MATLAB working copy with the uncommitted Walk sequence tab. Files compared: `BleLink.m`, `SimLink.m`, `ControllerApp.m`, `RecorderTab.m`, `TrialLogTab.m`, `WalkSeqTab.m`, `RobotView.m`, `ImuCalWindow.m`, `testList.m`, `paramInfo.m`, `configLines.m`, `crc32.m`, `lzssPack.m`, `lzssUnpack.m`, `buildFirmware.m`, `biped_controller.m`, `sequences/two_step.txt`, `sequences/right_leg_hold.txt`.

**Test files** (all in `tests/`, results in `tests/results_*.txt`):
- `tc` = `test_controller.py`, ported from `test_controller.m`
- `tt` = `test_teaching.py`, ported from `test_teaching.m`
- `tw` = `test_walkseq.py`, ported from `test_walkseq.m`
- `ti` = `test_imucal.py`, ported from `test_imu_cal.m`
- `tu` = `test_units.py`, new: the pieces underneath
- `tui` = `test_ui.py`, new: the screens with the simulated robot (pictures in `tests/ui_shots/`)

## P: Bluetooth link and protocol (`BleLink.m`, `SPEC.md` 6, `ControllerApp.onTimer`)

| # | Feature | Python | Status | Test |
|---|---|---|---|---|
| P1 | Nordic UART Service UUIDs: service, RX (write), TX (notify), DATA (OTA, write with response); robot name `ABC-Biped` | `protocol.py` | done | tu P4b, P5 |
| P2 | Scan by name (6 s), remember the address, reconnect without a scan (2 tries), RSSI | `blelink.py` (bleak) | done on Android with the real robot, by hand (see the top of this file); not tried from the Windows desktop | tc (gated, `BIPED_BLE_TEST=1`); tu P3d, P13b |
| P3 | Lines re-assembled from 20-byte notifications, stripped, empty dropped; junk over 500 bytes dropped | `protocol.LineAssembler`, `BleLink._on_data` | done | tu P3, P3b, P3c |
| P4 | PC writes ≥ 40 ms apart, without response, line + `\n` | `BleLink.send` | done (with a stand-in bleak client, no radio) | tu P4, P4b |
| P5 | Binary write to DATA with response; the MATLAB error text when the firmware has no DATA characteristic | `BleLink.write_data` | done (stand-in client) | tu P5, P5b |
| P6 | Compact telemetry `T<letter><locked>,<p×10>,<r×10>,<V×100>` (V -1 = none), state letters L S A W P H F X C O | `protocol.parse_telemetry` | done | tu P6, P6b, P6c; tc 1, 3a |
| P7 | Long telemetry `T,<ms>,<state>,<locked>,<pitch>,<roll>,<V>` | `protocol.parse_telemetry` | done | tu P7 |
| P8 | Joint lines `Q<ms>,<q×10>×4,<gait>` | `protocol.parse_joints` | done | tu P8; tt V9 |
| P9 | `ok`/`err` replies, `ev` events, `pv`/`pend`, `ver`, `ota` state lines; other lines go to the log as "robot: ..." | `Controller.on_line` | done | tc 2b, 3d, 3f, T1, F1, W3 |
| P10 | Keep-alive `k` every 1 s, only if nothing else was sent in that second | `Controller.on_timer` | done | tc 5e |
| P11 | Reply time-out 0.5 s → "no reply to '<cmd>'"; `r` 1.5 s; `u` 4 s (added 2026-12-04 in both apps: the robot answers Unlock after about 2.1 s); SLOW commands 3 s; NO_REPLY commands never waited for | `Controller.on_timer`, `send` | done | tc "no reply", T13; tu P11b, P11c; MATLAB checked headless |
| P12 | Link check: ignore the first 2 s after connecting, two misses in a row = link lost | `Controller.on_timer`, `link_lost` | done | tc 5a |
| P13 | Auto-reconnect every 3 s while wanted | `Controller.on_timer` | done | tc 5b, X8 |
| P14 | Disconnect marks the app disconnected first; a failed send = link lost | `Controller.disconnect`, `send` | done | tu P14, P14b |
| P15 | `sendSeq`: queued commands, one per 0.25 s tick; the queue is cleared when disconnected | `Controller.send_seq` | done | tc Z4, Z5, Z11 |
| P16 | Session log `logs/session_<yyyyMMdd_HHmmss>.csv` (`pc_time_s,dir,text`; tx / rx / info; `"` becomes `'`) | `Controller.log` | done | tc 7 |
| P17 | One thread runs the robot lines, the 0.25 s timer and the 50 ms sequence clock in order (MATLAB is single-threaded) | `Controller._clock_loop` | done | all tc / tt / tw |

## S: Simulated robot (`SimLink.m`)

| # | Feature | Python | Status | Test |
|---|---|---|---|---|
| S1 | The whole protocol and rules: lock/unlock, keep-alive time-out 3 s, w/s/b/u/l/k/tq/home/back/h/x/r/i/f/reboot/g/gt/o/o f, plist/pget/pset (+ walker-only constants)/psave/pload/pdef/map/sa/center, cal/q/j/p/wig, bb/bb get with drops, ver/ota begin/end/apply/abort, 10 Hz telemetry, Q stream, gait timing | `simlink.py` (line-by-line port) | done | every tc / tt / tw check runs against it |
| S2 | Test hooks: `drop_link`, `fall`, `set_at_home`, `restart`, `param`, `batt`, `mute`, `tilt`, `bb_drop`, `turn_plan`, `gyro_true`, `ori_sign` | `simlink.py` | done | tc 5a, 6, T9, 8a; tt R6 |
| S3 | `biped_controller('sim')`: open the app with the simulated robot | `python -m biped_app sim` | done (desktop) | tui UI1–UI4 |

## D: Main window, Drive tab (`ControllerApp.buildUi`, `refresh`, `onKey`)

| # | Feature | Python | Status | Test |
|---|---|---|---|---|
| D1 | Top bar on every tab (on a phone: on every screen, with a screen picker instead of tabs, because Android shows at most 5 tabs; a Simulated robot switch, new, swaps to the simulated robot while disconnected): Connect/Disconnect, CONNECTED / NOT CONNECTED, status line, battery, E-STOP. In MATLAB, Tuning / Motors / IMU calibration open separate windows; here they are tabs, because a phone has one window | `ui/app.py` `_build_top` | logic done; shown (desktop) | tc Z1, V21 (enable logic only) |
| D2 | Drive buttons and their enable rules (Unlock, Lock, Walk, Stop, Home, Reset, Rest, E-STOP) | `Controller.buttons` | done (logic); shown (desktop) | tc 2a, 3b, 4b, 6, R1 |
| D3 | Keys: Esc = E-STOP on every tab; U, L, W/Up, S/Space, H, R, P on the Drive tab only | `Controller.key`; Windows key hook in `ui/app.py` | logic done; the Windows key hook is installed by the app but no key was pressed in a check. **Not possible on Android** (no keyboard; E-STOP is the top-bar button) | tc keys ×4 |
| D3b | Walk (button, W, Up) runs `sequences/walk_button.txt` through the Walk sequence runner (the app's sequences folder, then the copy in the app); without the file a bare `w`; a second Walk while it runs does nothing. Stop (button, S, Space) sends `s` and, if Walk's sequence has not sent its w yet, ends it without locking (MATLAB `walk`, `stopWalk`, 2026-12-05) | `Controller.walk`, `stop_walk`, `walk_button_file`; `WalkSeqRunner.cancel`, `walked` | done | tw W28, W29, W30 |
| D4 | Rest = `h` then `l` | `Controller.rest` | done | tc R2 |
| D5 | Back up hidden; the robot refuses `back` | `buttons()["Back"] = False` | done | tc 3h |
| D6 | State colours from the tokens of `pc_controller/UI_DESIGN_SPEC.md` 9.1 (`C_*`): FALLEN/LIMP danger, LOCKED/HOLD/CAL caution, STANDING normal, moving active, else neutral; LOCKED / UNLOCKED label caution / normal; the state reads "waiting for the robot" before the first telemetry; no tilt text without a reading (2026-12-05) | `Controller.state_colour`, `state_word`, `tilt_text` | done; shown (desktop, phone layout on PC) | tc U1, U5; tui UI5c |
| D7 | Battery: "battery low: X V" caution bold below 3.50 V, "battery critical: X V, stop and charge" danger bold below 3.40 V (UI-ST-6, 2026-12-05) | `Controller.batt_text`, `batt_colour`, `batt_critical` | done | tc 8a, 8b, 8c |
| D8 | Tilt chart, last 10 s, pitch and roll | `Controller.hist`; `ui` `_draw_chart` | logic done; shown (desktop) | tui (picture) |
| D9 | "last reply" line and a log box of 200 lines | `set_reply`, `add_log` | done | tc 2b, W3 |
| D10 | A refusal (`err ...`, `no reply`) in the caution colour with its reason in words, e.g. "err w locked  (refused: the robot is locked)" (MATLAB `replyWords`); last_reply keeps the robot's line (UI-SAF-12, 2026-12-05) | `Controller.reply_words`, `REFUSAL_WORDS`; `ui` refresh | done | tc U3, U6 |
| D11 | E-STOP (top bar and Drive) `C_ESTOP` red, white bold text, on a 4 px yellow band; Stop + E-STOP the same red, bold (UI-SAF-2, 2026-12-05) | `ui` `_estop_band` | done | tui UI5a |
| D12 | The simulated robot named in the window title and the link label (UI-SH-3, 2026-12-05) | `Controller.link_text`; `ui` refresh | done | tc U4; tui UI5b |
| D13 | Top bar in two rows: Connect, link, status (and the Simulated robot switch, Python only) above, battery + stand side below, E-STOP spanning both at the right edge. Phone: Connect + E-STOP, then link and battery each on their own line (UI-SH-2) (2026-12-05) | `ui` `_build_top` | done; shown (desktop, phone layout on PC) | tui (picture) |
| D14 | Chart lines pitch `#0072B2`, roll `#D55E00` (UI-VD-3; the legend in words was already there) (2026-12-05) | `ui` `_draw_chart` | done; shown | tui (picture) |

## T: Tuning (a window in MATLAB, a tab here) and wiring

| # | Feature | Python | Status | Test |
|---|---|---|---|---|
| T1 | Table of every constant (plist → pv … pend) with its description; status text (saved / CHANGED / edits not sent) | `tuning_rows`, `tuning_status`, `params.param_info` | done | tc T1, T3, T5, D5 |
| T2 | Edit a value ("not sent"); Send changes = `pset <name> %.7g`; cleared when the robot answers `pv` | `edit_param`, `send_changes` | done | tc T3, T4, T6 |
| T3 | Read / Save on robot / Undo to saved / config.h values; after pload / pdef the app reads the list again | `on_line`, buttons | done | tc T7–T11 |
| T4 | Export config.h lines (configLines) | `params.config_lines`, `export_config` | done | tc T12, W8; tu T14 |
| T5 | Wiring drop-downs follow the robot's map; Apply wiring (duplicates refused), map swaps, plist read-back | `apply_wiring`, `sync_wiring_picks` | done | tc W1–W5 |
| T6b | zero*, rev_* and con_* rows are read-only in the table (2026-12-06): edits are refused with the screen that changes them | `edit_param`, `OWN_SCREEN` | python only | tc T15 |
| T6 | Center all / Leave: REMOVED from Tuning 2026-12-06 (the user: they repeat Motors' Center all and Leave; MATLAB not yet changed) | Motors tab | python only | tc W6, W7 (sent as from Motors) |
| T7 | Calibration command box; the robot's printout goes to the Tuning log | `tuning_cmd`, `tune_log` | done | tc T13, W3, M2 |
| T8 | Buttons enabled only while connected; Send only with edits; Export only with values | `ui/app.py` | shown (desktop) | tui (picture) |

## F: Firmware update over Bluetooth (`updateFirmware`, `lzssPack`, `crc32`, `buildFirmware`)

| # | Feature | Python | Status | Test |
|---|---|---|---|---|
| F1 | Lock, LZSS, CRC-32, `ota begin <hex>`, 128-byte chunks with a 4-byte offset, `ota end` (60 s) with `ota` status fallback, `ota apply`, wait for the reconnect (90 s), check `ver` | `Controller.update_firmware` | done | tc F2, F3, F4 |
| F2 | Refusals: bad_crc, too_big, not_a_program, gap | simulated robot + `ota_cmd` | done | tc F5–F8 |
| F3 | LZSS pack / unpack (same format, same greedy choices), CRC-32 | `ota.py` | done | tu F10–F13; tc F9 |
| F4 | `ver` asked up to 3 times | `read_version` | done | tc F3 |
| F5 | Compile a `.ino` with arduino-cli | `ota.build_firmware` | done (desktop only): needs arduino-cli, not on a phone. Not run in the tests | none |
| F6 | Update firmware dialog with progress | `ui` `_on_update_fw` | button shown (desktop); its file dialog was not opened in a check. **Not possible on Android yet**: Toga has no file picker there | none |

## M: Motors (a window in MATLAB, a tab here)

| # | Feature | Python | Status | Test |
|---|---|---|---|---|
| M1 | One row per joint: connector, slider −85..85, value, Home, Reversed, state | `motor_rows`; `ui` `_build_motors` | logic done; shown (desktop) | tc M1, M4, D1 |
| M2 | Slider values sent at most every 0.12 s, newest value only | `set_motor`, `flush_motors` | done | tc M5 |
| M3 | Clamped to ±85; Center one / Center all (named Home until 2026-12-06: Drive's Home is a different command) / Leave / Save on robot | `home_motor`, `leave_motors` | done | tc M2, M3, M6, M8, M9, D4 |
| M4 | Reversed = `pset rev_<j>`; a motor already at an angle is sent again | `set_reversed` | done | tc D2, D3 |
| M5 | Leaving motor mode (not CAL for over 1 s) clears the shown angles | `motor_rows` | done | tc M9 |

## Z: Servo zeros tab

| # | Feature | Python | Status | Test |
|---|---|---|---|---|
| Z1 | Read from robot (plist, and ver if not known). Since 2026-12-06 no button: the screen reads the zeros when it opens, or after a connect while open, at most every 3 s | `read_zeros`, `open_zeros` | python only (MATLAB keeps its button) | tc Z2, Z2b |
| Z2 | Left / Right leg straight (cal, q …) | `leg_straight` | done | tc Z4, Z5, Z6 |
| Z2b | Leg straight follows the stand the robot is in (2026-12-05): asks `i` and waits up to 3 s for a fresh "start R\|L now R\|L"; the other thigh -15 if this leg is the one ahead, +15 otherwise; no answer: the default stand (start_r), then left. Runs off the UI thread | `leg_straight`; `ui` `_bg` | done | tw W26, W27 |
| Z2c | Stand side: "start R\|L now R\|L" (and `pv start_r`) read into start_side / stand_side; the top bar's battery label adds "stands right/left foot ahead (now …)"; the Robot view's rest pose swaps the legs when the robot stands right foot ahead. Sim: `i` sends the line from start_r, `cal` swaps the legs and the q guard's sign follows start_r (2026-12-05) | `on_line`, `side_text`, `batt_text`, `view_pose`; `simlink.py` | done | tw W24, W25 |
| Z3 | Nudge ±1 / ±0.2 deg in the joint's forward direction (config.h SERVO_DIR × rev); quick clicks add up within 1.5 s | `nudge_zero`, `joint_dir` | done | tc Z7, Z8 |
| Z4 | Set [us], clamped 600..2400 | `set_zero` | done | tc Z9 |
| Z5 | Back to config.h | `zeros_to_config` | done | tc Z11 |
| Z6 | SERVO_ZERO_US / SERVO_DIR read from `firmware/biped_walker/config.h` | `read_firmware_config` | done (in the repository); on a phone it uses the MATLAB defaults | tc Z3; tu PATH2 |
| Z7 | Save for firmware: `pc_controller/zeros_for_firmware.txt` in the same format, plus a one-line request for Claude | `save_zeros_for_firmware` | done. Clipboard: done (desktop only), with Windows `clip.exe`, because Toga has no clipboard API | tc Z10 |
| Z8 | Status, "From config.h" column, enables | `zero_rows` | done (logic) | tc Z2 |

## X: Tests tab (`testList.m`, `runTest`, `runExternal`)

| # | Feature | Python | Status | Test |
|---|---|---|---|---|
| X1 | The 14 robot tests (name, script, options, set-up, description) | `testlist.TESTS` (a copy of `testList.m`: change both) | done | tc X1, X2 |
| X2 | Run a script: disconnect, output to `logs/test_<stamp>.txt` and the tab, reconnect at the end; refused with the simulated robot | `run_test`, `run_external`, `poll_test` | done (desktop only). **Not possible on Android**: the scripts are PC Python with bleak and the repository | tc X3, X6, X7, X8 |
| X3 | Stop + E-STOP: kill the process tree, reconnect, send E-STOP | `stop_test` | done (desktop only) | tc X9 |
| X4 | Quick checks (wig ?, wig, wig s, wig auto 5/0, g, ver, lt) | `testlist.QUICK`, `quick` | done; also works on a phone | tc X4, X5 |

## V: Robot view tab (`RobotView.m`)

| # | Feature | Python | Status | Test |
|---|---|---|---|---|
| V1 | Forward kinematics `solve` (sole arc, S0 1.68 mm, roll lever, stance) | `robotview.solve` | done | tt V2–V4, V6, V8 |
| V2 | Inverse kinematics `ik` | `robotview.ik` | done | tt V5, V7 |
| V3 | Gait plan `viewer_data.json` (default Bd48, bundled for the phone) | `load_plan`, `default_plan_file` | done | tt V1, V11 |
| V4 | Live: `tq` asked while the tab is open in Live mode, stopped when left, at most every 2 s; rest pose when no Q lines | `Controller.on_timer`, `view_pose` | done | tt V9, V20 |
| V5 | Foot tabs and margins, text, warning on one foot off the tab, tab drop-down | `describe`, `ViewState.set_tab` | done | tt V10, V12, V13 |
| V6 | Plan playback: play/pause, speed, time slider; live data does not overwrite the plan | `ViewState` | done | tt V14, V15 |
| V7 | Sandbox spinners and IK box; plan and sandbox send nothing | `ViewState` | done | tt V16–V19 |
| V8 | Side and front drawings | `ui` `_draw_view`, `robotview.front_view`, `tab_arc` | shown (desktop) | tui (picture) |
| V9 | Open plan... (file dialog) | `ui` `_on_open_plan` | button shown (desktop); its file dialog was not opened in a check. **Not possible on Android** (no file picker in Toga): the phone shows the bundled Bd48 plan | none |

## R: Recorder tab (`RecorderTab.m`)

| # | Feature | Python | Status | Test |
|---|---|---|---|---|
| R1 | Sample lines `#`+38 base64 (28 bytes): decode / encode, same as `tests/bb_fetch.py` | `recorder.decode`, `encode_sample`, `line_bytes` | done | tt R1, R2 |
| R2 | Download: `bb`, then `bb get 0 n 30`, `bbend`; ask again for the first gap (`… 70`), 3 more rounds; 4 s idle; locked only; link drop | `RecorderSession` | done | tt R4, R5, R6, R12 |
| R3 | Spectrum (detrend, Hann, zero-padded FFT) and the strongest peak 1..25 Hz | `spectrum`, `peak_above_1hz` | done | tt R3, R7 |
| R4 | Summary lines | `recorder.summary` | done | tw W14 (via the run log) |
| R5 | Auto-save `logs/bb_<stamp>.csv` with the COLS of `bb_fetch.py` | `RecorderSession._auto_save`, `save_file` | done | tt R8, R9 |
| R6 | Open file / Save as (CSV; missing du/gain/state columns filled in) | `open_file`, `save_file` | done (logic); the dialogs are shown (desktop). On a phone, Open loads the newest `bb_*.csv` in the app's log folder | tt R10, R11 |
| R7 | Five plots and the signal drop-down | `ui` `_draw_recorder` | shown (desktop) | tui (picture) |

## L: Trial log tab (`TrialLogTab.m`)

| # | Feature | Python | Status | Test |
|---|---|---|---|---|
| L1 | Append to `logs/trial_log.csv` (same 12 quoted columns; never rewritten); outcome from the list only; test text required | `triallog.TrialLog.add` | done | tt L3, L4 |
| L2 | App-filled fields: time, firmware, battery, tilt, constants changed this session (`pset` from this app; cleared by pdef/pload) | `TrialLog.add`, `settings`, `Controller.send` | done | tt L1, L3 |
| L3 | Tally "n of m hands-off"; touched never counts; stopped runs ignored; under 5 = too few | `triallog.tally` | done | tt L2, L5 |
| L4 | The file is read back when the app opens | `TrialLog.__init__` | done | tt L6 |
| L5 | Form, table (newest first) | `ui` `_build_trials` | shown (desktop) | tui (picture) |

## W: Walk sequence tab (`WalkSeqTab.m`, `pc_controller/sequences/`)

| # | Feature | Python | Status | Test |
|---|---|---|---|---|
| W1 | The language: parse every verb with the same argument rules and error messages; `#` comments; `repeat … end` depth | `walkseq.parse` | done | tw W1, W1b, W2, W3 |
| W2 | Runner verbs: stage, robot command (ok awaited; asked twice except w/f/s; err fails), wait, wait_state, wait_still, wait_lift, ramp, autotrim, contact, lean_if_back, after_walk, on_lift, repeat/end, reboot | `WalkSeqRunner._step_op` | done | tw W5–W9, W15, W16 |
| W2b | `reboot` waits for the robot's own "ev up <s>" (asking `i` every 3 s after the 9 s wait, back = connected, LOCKED/HOLD and up-time < time since the reboot + 3 s, gives up 60 s later), not the link state (added 2026-12-04 in both apps: Windows kept the old link and LOCKED for 10 s after a restart) | `WalkSeqRunner._step_op`, `on_line` (`up_s`) | done | tw W16b, W16c |
| W2c | A gyro calibration refused with `err g moving` is asked again 3 s later (reply wait 8 s), up to 4 tries; the 4th refusal fails the run; any other refusal unchanged (added 2026-12-04 in both apps: a hand moved the robot during the start-up g). Sim: `gyro_moved` (MATLAB `GyroMoved`) | `WalkSeqRunner._step_op`, `SimLink.gyro_moved` | done | tw W18, W19 |
| W2d | `wait_event <text> <timeout s>`: done when a robot line starting with text arrives after the verb starts (every "ev ..." line of the run kept with its time); fails "no '<text>' from the robot within N s" (added 2026-12-04 in both apps, for the firmware step sequencer) | `parse`, `_step_op`, `on_line` (`_evs`) | done | tw W21, W23 |
| W2e | Step sequencer lines: "ev seq step <n> <L\|R>" counts as a w (time of the last w, roll at w, triggers re-armed); "ev seq fail settle\|stopped <n>" fails the run with the steps done (2026-12-04) | `on_line` | done | tw W21, W22 |
| W2f | `contact`: default maxstep 0.6 deg of knee trim per round (was 9; the unlimited first round threw the robot over on 2026-12-04 10:03) | `_step_op` | done | (no check in either app) |
| S1b | Sim: the walker's hidden pget/pset constants (notch2_*, fin_s, ch_*, sq_*, start_r, pred_c, pred_ms); `w N` step sequencer (refused locked / not RUN / not standing; "ev seq step / landed / done", a lock gives "ev seq fail stopped"); `seq_fail_settle` (MATLAB `SeqFailSettle`) (2026-12-04). As firmware d5d5ddc5 (2026-12-05): plain `w` steps until `s`; `wc` = the bare gait clock; `s` between steps ends at once with "ev seq done n", inside a step completes it first; a second w while stepping: "err w already_stepping". ch_ff and ch_mem (default 0, firmware not installed yet) added 2026-12-06 | `simlink.py` | done | tw W21, W22 |
| W2g | The plan's sequence files phase0_hold_right_held, phase0_hold_left_held, phase2_stop_and_go; right_leg_hold_rest_swapped deleted; `tools/sync_resources.py` now also removes bundled copies of deleted sequences | `resources/sequences` | done | tw W20; tu PATH3 (also flags extra copies) |
| W2h | `wc` (the bare gait clock) counts as a w for the triggers and the time since w; its reply is awaited as "ok w" / "err w" and it is never sent twice. Sequences two_step, right_leg_hold, phase0_hold_left_held, phase0_hold_right_held send wc; new working_walk (w 4), working_walk_loop (plain w), walk_button (2026-12-05) | `_step_op`, `_ask`, `_asked`; `Controller.send`; `resources/sequences` | done | tw W1, W12, W28; tc 2b, 3c |
| W3 | Run folder `logs/walkseq_<stamp>/`: sequence.txt, run_log.txt, telemetry.csv (same header), recorder.csv, summary.txt. One difference: two runs started within the same second get `_1`, `_2` added to the name (MATLAB would reuse the folder) | `_begin_run`, `_end_run` | done | tw W7, W10, W11, W14 |
| W4 | Failure detection: FALLEN/LIMP, tilt over 45° (E-STOP sent), self-lock, refusal, no answer, a wait running out, link lost over 4 s | `tick`, `on_line` | done (fall, refusal); the others are ported but have no check | tw W12, W15 |
| W5 | "Where" text (line, stage, seconds into the stage, after the last w) and fall direction | `_where`, `fall_way` | done | tw W4, W12 |
| W6 | Run once / Repeat n; a failed run ends the repeats | `start`, `_end_run` | done | tw W13, W16 |
| W7 | Stop sequence (lock) | `abort` | ported, no check | none |
| W8 | Request file `logs/walkseq_request.txt` (`file=`, `runs=`) and status file `logs/walkseq_status.txt` | `_poll_request`, `_write_status` | done | tw W17 |
| W9 | The editor's text is kept in `sequences/last.txt`; it opens with last.txt, else two_step.txt (on a phone: the bundled copy) | `WalkSeqRunner.__init__`, `start` | done | tw W5 (writes last.txt into a temporary folder) |
| W10 | `camera <s> [index]`: `tests/track_joints.py record` into the run folder; a stop file at the end | `_start_camera` | done (desktop only), no check. **Not possible on Android**: the webcam recorder is a PC script | none |
| W11 | `beep [n]` | `walkseq._beep` (Windows `winsound`) | done (desktop); on a phone it does nothing yet | tw (beep stubbed) |
| W12 | After a failure: fetch the flight recorder once the robot is locked (1.5 s on), save recorder.csv, then end the run | `_tick_failing`, `_save_recorder` | done | tw W14 |
| W13 | Check, Open, Save as, the editor, the log, the tally | `check_text`, `open_file`, `save_file`; `ui` | logic done; shown (desktop). On a phone, Open picks from the sequences folder (no file picker) | tw WP1 |

## I: IMU calibration (a window in MATLAB, a tab here) (`ImuCalWindow.m`)

| # | Feature | Python | Status | Test |
|---|---|---|---|---|
| I1 | Six steps and their texts, Back / Skip / action enables, "not connected" before Connect | `imucal.ImuCal.go_step`, `buttons` | done | ti I1, I1b, I1c, I5 |
| I2 | Gyro bias `g`, done / time-out | `press`, `on_line`, `on_timer` | done | ti I2, I2b |
| I3 | Gyro scale: `gt` turns, axis / purity / 90° rules, 2 per axis, new `gs_*` = old × ratio, range question | `_on_turn`, `_apply_scale` | done | ti I3–I3d |
| I4 | Upright `o`, front down `o f` (tip ≥ 55° asked), check signs, save `l` + `psave`, `pget ori`; tilt too small; wrong sign | `press`, `_check_signs` | done | ti I4–I6b |
| I5 | Pictures, live torso, bubble, still lamp | `ui` `_draw_imu` (simpler drawings than MATLAB) | shown (desktop) | tui (picture) |

## Files written: compatible with the MATLAB app

| File | Same format | Test |
|---|---|---|
| `pc_controller/logs/session_*.csv` | yes | tc 7 |
| `pc_controller/logs/trial_log.csv` | yes; the two apps append to the same file | tt L3, L6 |
| `pc_controller/logs/bb_*.csv`, `recorder.csv` | yes (COLS of `bb_fetch.py`) | tt R9 |
| `pc_controller/logs/walkseq_*/…`, `walkseq_request.txt`, `walkseq_status.txt` | yes | tw W7, W10, W17 |
| `pc_controller/logs/test_*.txt` | yes | tc X8 |
| `pc_controller/zeros_for_firmware.txt` | yes | tc Z10 |
| `pc_controller/sequences/*.txt`, `last.txt` | yes (the tests use a temporary folder, so `last.txt` is untouched) | tw W1 |

## Not ported, on purpose

- **The MATLAB test and screenshot scripts** (`test_hardware.m`, `test_ota_hw.m`, `test_tuning_hw.m`, `test_wiring_hw.m`, `screenshot_*.m`, `air_walk.m`, …). They drive the MATLAB app itself. The Python equivalents are `tests/*.py`.
