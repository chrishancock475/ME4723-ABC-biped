# Biped controller apps: user interface design specification

| | |
|---|---|
| Document | UI-SPEC-001, revision A (draft) |
| Date | 2026-12-05 |
| Applies to | the MATLAB app (`pc_controller`, `biped_controller`), the Python desktop app and the Android app (`pc_controller_py`, one Toga codebase) |
| Companion documents | `SPEC.md` (functions, protocol, acceptance tests), `TEAMMATE_GUIDE.md` (user guide), `pc_controller_py/PARITY.md` (feature parity) |
| Owner | Team ABC (ME 4723, G02) |

This document says how the three apps **look and behave on screen**. `SPEC.md` says what they do; where the two disagree, `SPEC.md` and the firmware win on function and this document wins on presentation.

**Requirement words** follow ISO/IEC Directives Part 2: **shall** = required, **should** = recommended, **may** = allowed. Each requirement has an ID (`UI-<area>-<n>`) so the verification table (section 14) and future changes can refer to it.

---

## 1. Scope and purpose

The apps drive a 4-joint educational biped over Bluetooth LE. They are used:
- on the lab bench, to calibrate, tune and test the robot (desktop: MATLAB or Python);
- at the expo, to demonstrate walking and balance, often from a phone held in one hand while the other hand guards the robot.

This document covers: the screen layout, safety-related controls, how robot state is shown, colour, type, sizes, wording, keyboard and touch input, accessibility, and what may differ between the three apps. It does not cover the protocol, the firmware or the control design.

**Status of the current apps against this document:** section 13 lists every place they do not meet it yet.

---

## 2. Referenced standards and guidelines

The apps are not a certified machine controller. These documents are used as **design references**: the requirements below cite the clause they come from, so a reviewer can trace each one.

| Ref | Document | Used for |
|---|---|---|
| [ISO 9241-11] | ISO 9241-11:2018, Ergonomics of human-system interaction: Usability: definitions and concepts | users, goals and context of use (section 3) |
| [ISO 9241-110] | ISO 9241-110:2020, Interaction principles | the seven principles (section 4) |
| [ISO 9241-112] | ISO 9241-112:2017, Principles for the presentation of information | detectability, discriminability, consistency of the state display (section 7) |
| [ISO 9241-125] | ISO 9241-125:2017, Guidance on visual presentation of information | text size, colour use, grouping (section 9) |
| [ISO 13850] | ISO 13850:2015, Safety of machinery: Emergency stop function: Principles for design | E-STOP look and behaviour, by analogy (section 6) |
| [IEC 60204-1] | IEC 60204-1:2016+A1:2021, Safety of machinery: Electrical equipment of machines, clause 10.7 | red actuator on a yellow background (section 6) |
| [IEC 60073] | IEC 60073:2002, Coding principles for indicators and actuators | meaning of red / yellow / green / blue (section 7) |
| [ISA-101] | ANSI/ISA-101.01-2015, Human Machine Interfaces for Process Automation Systems | neutral background, colour reserved for meaning (section 9) |
| [WCAG] | W3C Web Content Accessibility Guidelines 2.2 (2023), level AA | contrast 1.4.3 and 1.4.11, use of colour 1.4.1, target size 2.5.8, reflow and resize (section 11) |
| [M3] | Google Material Design 3 and the Android accessibility guidelines | phone touch targets (48 × 48 dp), type scale, spacing (sections 9, 10) |
| [Fluent] | Microsoft Windows app design guidance (Fluent) | desktop keyboard access and focus (section 10) |
| [MW] | MathWorks, "Develop apps programmatically" (`uifigure`, `uigridlayout`), R2024a | MATLAB layout rules (section 12) |

**Safety note [ISO 13850].** The on-screen E-STOP is a **software stop over a radio link**. It is not a safety-rated emergency stop, and it can fail (link lost, phone asleep, app frozen). The robot's own protections (boots LOCKED, locks after 3 s without a keep-alive, fall detection) and **switching off its battery** are the real last resort. The apps shall never claim otherwise (UI-SAF-9).

---

## 3. Users and context of use [ISO 9241-11]

| User | Goal | Where, with what | What matters most |
|---|---|---|---|
| **Operator** (any team member) | stand the robot up, walk, stop, recover from a fall | bench or floor; PC or phone; one hand often on or near the robot | E-STOP reach, the robot's state at a glance, few buttons |
| **Tuner** (firmware / controls lead) | change constants, set servo zeros, run test sequences, read recordings | bench; desktop; robot hung or held | exact numbers, what was sent and what the robot answered, logs |
| **Demonstrator** (expo) | show the robot to visitors, explain what it does | expo hall: noise, bright light, crowd, distractions; phone or laptop | large state text, readable from 1–2 m, no surprises, quick recovery |
| **New teammate / grader** | learn what the robot does | desktop with the simulated robot | plain words, explanations next to the controls |

Context facts the design must respect:
- **One Bluetooth link at a time.** The robot accepts one central; the MATLAB app, the Python app and the phone exclude each other.
- **The robot is the authority** (`SPEC.md` section 4): it refuses a command it cannot do and says why (`err <cmd> <reason>`). The app greys out buttons to help the user, but never assumes a command worked until the robot answers.
- **Telemetry** arrives at about 10 Hz; a reply is expected within 0.5 s; the keep-alive goes every 1 s and the robot locks itself after 3 s without one.

---

## 4. Design principles [ISO 9241-110]

| Principle (ISO 9241-110) | What it means here |
|---|---|
| Suitability for the task | The Drive screen holds everything an operator needs; tuning and test tools live on their own screens. |
| Self-descriptiveness | Every control says what it does in words; the state of the robot is always on screen; every refusal from the robot is shown with its reason. |
| Conformity with user expectations | The same word, colour and place for the same thing on all three apps and every screen. Red only means stop / danger. |
| Learnability | Each screen starts with one sentence saying what it is for; tooltips (desktop) or helper text (phone) explain what a button does to the robot. |
| Controllability | The user starts every motion; nothing moves the robot by itself except the firmware's own protections. A running sequence can always be stopped. |
| Use-error robustness | Buttons that the robot would refuse are disabled; actions that cannot be undone ask first; E-STOP never asks. |
| User engagement | Fast, visible feedback: the button press, the robot's answer and the state change show within the times in section 8. |

---

## 5. Information architecture

### 5.1 Screens

Every app has the same **global shell** (5.2) and the same screens, in this order (most used first):

| # | Screen | Purpose | MATLAB | Python desktop | Android |
|---|---|---|---|---|---|
| 1 | **Drive** | state, motion commands, tilt chart, reply log | tab | tab | screen |
| 2 | **Tests** | one-click checks and quick commands | tab | tab | screen |
| 3 | **Servo zeros** | set the straight-down pulse of each joint | tab | tab | screen |
| 4 | **Robot view** | live / planned / sandbox drawing of the legs | tab | tab | screen |
| 5 | **Recorder** | download and plot the flight recorder | tab | tab | screen |
| 6 | **Trial log** | record what was tested and what happened | tab | tab | screen |
| 7 | **Walk sequence** | write and run scripted sequences | tab | tab | screen |
| 8 | **Tuning** | read / change / save control constants, firmware update | window | tab | screen |
| 9 | **Motors** | one servo at a time with sliders | window | tab | screen |
| 10 | **IMU calibration** | orientation and gyro calibration steps | window | tab | screen |

- **UI-IA-1** The screen names above **shall** be used word for word in all three apps.
- **UI-IA-2** On Android, screens **shall** be chosen from a single "Screen" picker below the global shell (Toga has no tabs that fit a phone); the picker **shall** show the current screen's name.
- **UI-IA-3** A screen that changes the robot's saved settings or firmware (Tuning, Servo zeros, Motors, IMU calibration) **should** say so in its first line.

### 5.2 Global shell

The shell is visible on every screen and never scrolls away.

| Element | Content | Desktop position | Android position |
|---|---|---|---|
| Connect / Disconnect | one button, label follows the link | top bar, left | top row, left |
| Link indicator | CONNECTED / NOT CONNECTED / RECONNECTING, plus the status text | top bar, after Connect | second row |
| Battery | `battery: 3.95 V`, warning and critical colours (8.3) | top bar, right | second row |
| Stand side | `stands right foot ahead` (and `(now left)` when different) | top bar, after battery | second row |
| Simulated robot switch | only where offered | top bar | third row |
| **E-STOP** | see section 6 | top bar, **far right** | top row, **right**, full height |

- **UI-SH-1** The shell **shall** sit outside every scroll container, so E-STOP and the link state stay on screen while a screen scrolls.
- **UI-SH-2** Text in the shell **shall not** run together: each item has its own label with at least 8 px / 8 dp between items.
- **UI-SH-3** The simulated robot **shall** be named in the window title ("Biped controller (simulated robot)") and in the link indicator, so a demo on the simulation is never mistaken for the robot.

---

## 6. Safety-related controls [ISO 13850, IEC 60204-1, IEC 60073]

### 6.1 E-STOP

| ID | Requirement |
|---|---|
| **UI-SAF-1** | E-STOP **shall** appear in the global shell on every screen, and as the largest control on the Drive screen. |
| **UI-SAF-2** | E-STOP **shall** be red (`--estop` in 9.1) with white bold text "E-STOP", and **should** sit on a yellow (`--estop-surround`) border or band at least 4 px / 4 dp wide [IEC 60204-1 10.7.1]. |
| **UI-SAF-3** | Size: desktop at least 120 × 44 px in the shell and the full width of the Drive control column; Android at least 48 dp high and 120 dp wide, and on the Drive screen the full width of the screen [M3, WCAG 2.5.8]. |
| **UI-SAF-4** | One press or tap **shall** send `x` at once, ahead of any queued command and without waiting for the keep-alive (`SPEC.md` section 5). It **shall never** ask for confirmation, need a long press or a double tap. |
| **UI-SAF-5** | E-STOP **shall never** be hidden or moved by a mode, dialog or running sequence. While disconnected it may be disabled, and then **shall** show why ("not connected") on hover or as helper text. |
| **UI-SAF-6** | Desktop: **Esc** sends E-STOP from every window and screen, including while a text field has the focus. |
| **UI-SAF-7** | After E-STOP the app **shall** show LIMP / LOCKED as soon as the robot reports it, and the only motion path offered is **Reset**, which does not restart motion by itself [ISO 13850 4.1.4: resetting does not restart]. |
| **UI-SAF-8** | Any other red button (for example the Tests screen's "Stop + E-STOP") **shall** also send `x` first. Red **shall not** be used for any button that does not stop the robot. |
| **UI-SAF-9** | The apps **shall not** call E-STOP a "safety" or "emergency stop circuit". The user guide states that the battery switch is the last resort. |

### 6.2 Motion commands and their enabling

The robot decides; the app enables a button only when the robot would accept it (use-error robustness). The table is the target for all three apps; the robot's states are `SPEC.md` section 6.

| Button (desktop key) | Enabled when | Otherwise |
|---|---|---|
| Unlock (U) | connected, state LOCKED or HOLD, robot locked | disabled |
| Lock (L) | connected, robot unlocked | disabled |
| Walk (W / ↑) | connected, unlocked, STANDING | disabled |
| Stop (S / Space) | connected | disabled |
| Home (H) | connected, unlocked, STANDING | disabled |
| Reset (R) | connected, FALLEN or LIMP | disabled |
| Rest (P) | connected, state known and not FALLEN / LIMP | disabled |
| E-STOP (Esc) | connected | disabled with reason (UI-SAF-5) |

- **UI-SAF-10** Disabled buttons **shall** stay in place (never hide them), so the layout does not jump; Back up stays hidden until its gait exists (`SPEC.md` 7.1).
- **UI-SAF-11** Stop **should** be the largest button after E-STOP and sit next to Walk, so the stop for a moving robot is never further away than the start.
- **UI-SAF-12** A robot refusal (`err w locked`) **shall** appear in the reply line in the warning colour, with the reason in words where one is known ("refused: the robot is locked").

### 6.3 Confirmations

| Action | Confirmation |
|---|---|
| E-STOP, Stop, Lock, Rest | **never** |
| Unlock, Walk, Home, Reset | none (the robot's own checks apply) |
| Save on robot (`psave`), Save for firmware, Undo to saved / config.h values | one dialog that names what changes and that it lasts |
| Firmware update over Bluetooth | one dialog that names the file, the size and that the robot goes LIMP and LOCKED |
| Starting a walk sequence | none on desktop; Android **should** ask once per session ("Run on the robot, not the simulation?") |

- **UI-SAF-13** Confirmation dialogs **shall** name the action on the confirm button ("Install", "Save on robot"), never "OK" / "Yes" [Fluent, M3].

---

## 7. Presenting the robot's state [ISO 9241-112, IEC 60073, ISA-101]

### 7.1 State word

- **UI-ST-1** The Drive screen **shall** show the state word (STANDING, WALKING, LOCKED ...) as the largest text on the screen: desktop 26 pt bold, Android 32 sp bold.
- **UI-ST-2** The state **shall** be shown in words **and** colour, never colour alone [WCAG 1.4.1].
- **UI-ST-3** Before the first telemetry line the state **shall** read "waiting for the robot" (not "-").
- **UI-ST-4** Under the state word: LOCKED / UNLOCKED, pitch and roll with sign and one decimal (`pitch +2.4 deg  roll -0.3 deg`).

### 7.2 State colours

Colour follows IEC 60073 meanings and ISA-101's rule that colour is kept for meaning on a neutral background.

| State | Meaning | Token | Colour |
|---|---|---|---|
| FALLEN, LIMP | danger: the robot is down or powerless | `--state-danger` | `#B00020` |
| LOCKED, HOLD, CAL | caution: safe, but will not move until told | `--state-caution` | `#8A5A00` |
| STANDING | normal: balancing, ready | `--state-normal` | `#1B7A1B` |
| WALKING, STARTING, STOPPING, HOMING | moving: watch the robot | `--state-active` | `#0B5CAD` |
| waiting, unknown | no information | `--state-neutral` | `#595959` |

Each colour meets 4.5:1 against both backgrounds in 9.1, so it may also be used for small text (contrast figures in 9.1).

### 7.3 Link, battery, stand side

- **UI-ST-5** Link: CONNECTED in `--state-normal`, NOT CONNECTED in `--state-danger`, RECONNECTING in `--state-caution`.
- **UI-ST-6** Battery (single 18650 cell): normal text at 3.50 V and above; `--state-caution` bold below 3.50 V ("battery low"); `--state-danger` bold below 3.40 V ("battery critical: stop and charge"). No reading shows `battery: -`.
- **UI-ST-7** Stand side: `stands right foot ahead` / `left foot ahead` from the robot's status line (`start R now R`); when the current stand differs, add `(now left)`. Before the robot has said, show nothing (not a guess).
- **UI-ST-8** Signal strength (RSSI) **should** be shown in the link status text when known.

---

## 8. Feedback and timing

| ID | Event | The app shall show | Within |
|---|---|---|---|
| UI-FB-1 | a button press | the command in the reply log (`> w`) | 0.1 s |
| UI-FB-2 | the robot's answer | `ok w` / `err w locked` in the "last reply" line | when it arrives |
| UI-FB-3 | no answer | "no reply to w" in `--state-caution` | 0.5 s after the press (`SPEC.md` section 5) |
| UI-FB-4 | a state change | the new state word and colour | the next telemetry line (≤ 0.2 s) |
| UI-FB-5 | link lost | RECONNECTING and the state "waiting for the robot" | 1.5 s after the last line |
| UI-FB-6 | a long task (firmware update, recorder download, sequence) | a progress bar or step counter with a Cancel / Stop | 1 s after it starts |

- **UI-FB-7** The reply log **shall** time-stamp each line (`hh:mm:ss`), newest at the top, and keep at least the last 200 lines on screen.
- **UI-FB-8** Telemetry lines **shall not** flood the reply log; they go to the session CSV only.

---

## 9. Visual design

### 9.1 Colour tokens

| Token | Value | Use | Contrast (on `#F0F0F0` / on `#FFFFFF`) |
|---|---|---|---|
| `--bg-desktop` | `#F0F0F0` (MATLAB `uifigure` default) | desktop background | |
| `--bg-phone` | `#FFFFFF` | phone background | |
| `--text` | `#1A1A1A` | body text | 15.3 / 17.4 |
| `--text-secondary` | `#595959` | helper text, units | 6.15 / 7.00 |
| `--state-danger` | `#B00020` | 7.2 | 6.43 / 7.33 |
| `--state-caution` | `#8A5A00` | 7.2 | 5.20 / 5.93 |
| `--state-normal` | `#1B7A1B` | 7.2 | 4.79 / 5.46 |
| `--state-active` | `#0B5CAD` | 7.2 | 5.85 / 6.67 |
| `--estop` | `#C62828`, text `#FFFFFF` | E-STOP only | white text on it 5.62 |
| `--estop-surround` | `#FFD200` | E-STOP border | against `--text` 12.0 |
| `--chart-pitch` | `#0072B2` (Okabe-Ito blue) | pitch line | 4.55 |
| `--chart-roll` | `#D55E00` (Okabe-Ito vermilion) | roll line | 3.39 (graphic: 3:1 needed) |

- **UI-VD-1** Text and its background **shall** meet 4.5:1, and text of 18 pt (14 pt bold) or larger 3:1 [WCAG 1.4.3]; chart lines, borders of inputs and the focus ring 3:1 [WCAG 1.4.11].
- **UI-VD-2** No colour outside this table **shall** be added without a row here. Backgrounds stay neutral [ISA-101].
- **UI-VD-3** The chart pair blue / vermilion is distinguishable with the common colour-vision deficiencies; the chart **shall** also label the lines in words ("pitch (+ forward) blue, roll orange").

### 9.2 Type

| Role | Desktop (pt) | Android (sp) | Weight |
|---|---|---|---|
| State word | 26 | 32 | bold |
| E-STOP (Drive screen) | 20 | 24 | bold |
| Shell items (link, battery) | 14 | 16 | link bold |
| Buttons | 12 | 16 | Walk, Stop bold |
| Body, tables | 12 | 14 | regular |
| Helper text | 11 | 14 | regular, `--text-secondary` |
| Logs, numbers in tables | 11 monospace | 12 monospace | regular |

- **UI-VD-4** Fonts: the platform's UI font (MATLAB / Windows: Segoe UI; Android: Roboto); monospace for logs and code.
- **UI-VD-5** Android sizes are in sp so they follow the phone's text-size setting [M3].

### 9.3 Spacing and grouping [ISO 9241-125]

- **UI-VD-6** An 8-unit grid (8 px desktop, 8 dp phone): 8 between related controls, 16 between groups, 24 around screen edges on desktop and 16 on the phone.
- **UI-VD-7** Controls that act on the robot's motion are one group; tools (Tuning, Motors, IMU) are another; they are never mixed in one row.

### 9.4 Numbers and units

- **UI-VD-8** Every number on screen carries its unit, separated by a space (`3.95 V`, `+2.4 deg`, `1315 us`). Angles: one decimal, sign always shown. Volts: two decimals. Pulses: whole microseconds.
- **UI-VD-9** Sign conventions are written once per screen where angles are entered ("+ = forward").

---

## 10. Input

### 10.1 Keyboard (desktop) [Fluent]

| Key | Action |
|---|---|
| Esc | E-STOP (always, UI-SAF-6) |
| U / L | Unlock / Lock |
| W or ↑ | Walk |
| S or Space | Stop |
| H | Home |
| R | Reset |
| P | Rest |

- **UI-IN-1** Letter keys **shall not** act while a text field or table cell has the focus (typing "w" in a sequence must not walk the robot); Esc always acts.
- **UI-IN-2** Desktop buttons show their key in the label (`Walk  (W / Up)`). The Android app **shall not** show key hints.
- **UI-IN-3** Every control **shall** be reachable with Tab and show a visible focus ring.

### 10.2 Touch (Android) [M3, WCAG 2.5.8]

- **UI-IN-4** Touch targets at least 48 × 48 dp, with at least 8 dp between targets.
- **UI-IN-5** Motion and safety commands use single taps only: no swipes, long presses or gestures.
- **UI-IN-6** Button labels in sentence case ("Walk", not "WALK"), so labels read the same on every platform (UI-IA-1).
- **UI-IN-7** Portrait orientation; the screen **should** stay on while connected.

---

## 11. Accessibility [WCAG 2.2 AA]

- **UI-AC-1** Contrast per UI-VD-1; colour never the only cue (UI-ST-2).
- **UI-AC-2** Android: the layout works at 200 % font scale without text overlapping; long screens scroll (the shell does not, UI-SH-1).
- **UI-AC-3** Every button and input has a text label usable by a screen reader (Android content description; MATLAB `Tooltip` plus text). Icon-only buttons are not used.
- **UI-AC-4** Nothing flashes more than three times a second.

---

## 12. Platform rules and allowed differences

| Topic | MATLAB (R2024a) | Python desktop (Toga) | Android (Toga) |
|---|---|---|---|
| Window | one `uifigure` laid out with `uigridlayout` [MW]; minimum 1180 × 800 px | one main window, 1180 × 820 | full screen, portrait |
| Tuning, Motors, IMU calibration | separate windows from shell buttons | tabs | screens |
| Navigation | `uitabgroup` | `OptionContainer` | "Screen" picker |
| Keyboard | `WindowKeyPressFcn` | hooked on the window | none |
| Files | `uigetfile` / `uiputfile` | dialogs | the app's own folders |
| Clipboard | MATLAB clipboard | `clip.exe` | none |

- **UI-PL-1** Allowed differences are only those in this table. Everything else (screen names, button words, colours, enabling rules, state words, units) **shall** be identical, and `PARITY.md` lists each feature with its check.
- **UI-PL-2** A new feature in the MATLAB app **shall** be added to the Python app and to `PARITY.md` (team rule), and its screen elements **shall** follow this document.
- **UI-PL-3** The apps **shall** read and write the same files (`logs/`, `trial_log.csv`, `sequences/`, `zeros_for_firmware.txt`) so a session can move between them.

---

## 13. Current apps against this document (gap list, 2026-12-05)

Found by reading `ControllerApp.m`, `pc_controller_py/src/biped_app/ui/app.py` and the screenshots in `pc_controller_py/shots/`.

**MATLAB app, 2026-12-05 evening:** G2, G3, G4, G6, G7 and G10 are fixed in `+biped/ControllerApp.m` (display code only; commands, link and robot logic unchanged), together with UI-SH-3 (the simulated robot named in the title and the link label) and a two-row top bar so that E-STOP stays on screen with a long battery warning (UI-SH-1, UI-SH-2). Checked by `tests/test_controller.m` U1 to U6 and 8a to 8c on the simulated robot, and by screenshots of six states. Left open in the MATLAB app: the stand-side text shares the battery label, so it takes the battery's warning colour; a disabled E-STOP (not connected) is drawn faded by MATLAB. The Python desktop and Android apps are not changed yet (G1, G5, G8, G9 are Android only).

| # | Gap | Requirement | Where |
|---|---|---|---|
| G1 | Android second row runs "NOT CONNECTED" into "battery: -" with no space | UI-SH-2 | Android shell |
| G2 | State colours: LOCKED `#BF6600` (3.60:1) and STANDING `#008C00` (3.88:1) fail 4.5:1 for small text on `#F0F0F0`; the large state word passes, the small LOCKED label does not | UI-VD-1, 7.2 | all apps |
| G3 | E-STOP `#D91A1A` without a yellow surround | UI-SAF-2 | all apps |
| G4 | The state reads "-" before telemetry | UI-ST-3 | all apps |
| G5 | Android buttons are all capitals and show desktop key hints ("WALK (W / UP)") | UI-IN-2, UI-IN-6 | Android |
| G6 | No critical battery level (only the 3.5 V warning) | UI-ST-6 | all apps |
| G7 | Refusals (`err ...`) are shown in the normal text colour | UI-SAF-12 | all apps |
| G8 | Android: no "run on the robot?" question before a walk sequence | 6.3 | Android |
| G9 | Android: what happens when the app goes to the background (keep-alive stops, robot locks after 3 s) is not shown to the user | UI-FB-5 | Android |
| G10 | Chart colours are MATLAB's defaults (pitch `#0072BD`, roll `#D95319`, about 3.4:1: passes) rather than the tokens in 9.1; the Python chart colours are not checked yet | UI-VD-2 | Drive chart |

Already met, checked in the code: drive keys act only on the Drive screen in both desktop apps (which has no text fields), and Esc always sends E-STOP (UI-IN-1, UI-SAF-6).

---

## 14. Verification

| Requirement group | Method | Where |
|---|---|---|
| UI-SAF-1..8, UI-SAF-10..13 | automated, against the simulated robot | `pc_controller/tests/test_controller.m`, `test_walkseq.m`; `pc_controller_py/tests/` |
| UI-SAF-4 timing (E-STOP to LIMP ≤ 0.2 s) | on the robot, held in the hand, with the recorder | `SPEC.md` acceptance test 4 |
| UI-ST, UI-FB | automated (simulated robot) plus a screenshot review of each screen | `pc_controller_py/tests/test_ui.py` (`tests/ui_shots/`) |
| UI-VD-1, UI-AC-1 | contrast measured from the token values (section 9.1) | this document; recheck when a colour changes |
| UI-IN-4, UI-AC-2 | on the phone: 48 dp targets, 200 % font scale | manual, screenshots in `pc_controller_py/shots/` |
| UI-PL-1 | `PARITY.md` row by row | each port |

A change to any screen **shall** be checked against the requirements it touches, and section 13 updated.

---

## 15. Revision history

| Rev | Date | Change |
|---|---|---|
| A | 2026-12-05 | First draft: requirements from the apps as built (MATLAB v1 of 2026-11-14 and later, Python port of 2026-12-04) and the referenced standards; gap list G1 to G10. |
