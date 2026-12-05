# pc_controller_py: the biped controller in Python (Windows desktop and Android)

This is a port of the MATLAB app in [`../pc_controller`](../pc_controller/README.md) to Python. It is **one codebase**: Briefcase builds it as a Windows desktop app and as an Android app. It drives the Team ABC biped over Bluetooth LE with the same protocol. It writes the same files (session logs, `trial_log.csv`, recorder CSVs, walk-sequence run folders, `zeros_for_firmware.txt`) and reads the same `sequences/*.txt`.

- **What is ported, and what checks it:** [PARITY.md](PARITY.md). A feature counts as ported only when its row there says **done** and a check passes.
- **Robot safety lives in the firmware, unchanged.** The robot:
  - boots LOCKED;
  - refuses motion until it is unlocked;
  - locks itself after 3 s without the keep-alive `k`;
  - goes limp on E-STOP `x`.

  The app sends the keep-alive from its own thread, not the screen's. The E-STOP button sits in the top bar above the tabs, so it is on every screen. On Windows, Esc also sends E-STOP.

> **Status, 2026-12-04:**
> - The protocol, the simulated robot and all the app logic are ported. Their checks pass against the simulated robot (see *Tests* below).
> - The screens run on Windows (Toga 0.5.7) with the simulated robot. A picture of each is in `tests/ui_shots/` after `tests/test_ui.py`.
> - The Android app builds: `build\biped_app\android\gradle\app\build\outputs\apk\debug\app-debug.apk`, a 65 MB debug APK made on 2026-12-04. It holds bleak 3.1.0, numpy 1.26.2 and toga-android 0.5.7, for arm64 phones and the x86_64 emulator. It was installed on a Samsung Galaxy (Android 17) and used there with the simulated robot: Connect, Unlock, Walk, E-STOP and Robot view work. With the real robot (held in the hand), on 2026-12-04, from the phone: Connect, LOCKED telemetry at 10 Hz, keep-alive, Unlock, and E-STOP (robot LIMP 0.18 s after the tap) all worked. The desktop app has not been tried with the real robot.
> - **Nothing has been tried on the real robot or on a phone.**

## Choice of toolkit: Toga + Briefcase (BeeWare), with bleak

| Candidate | Desktop + Android from one codebase | Bluetooth LE on Android | Android build on Windows |
|---|---|---|---|
| **Toga + Briefcase + bleak** (chosen) | yes | **bleak ≥ 3.1 has an official Android backend for Briefcase apps** (Chaquopy). It asks for the Bluetooth permissions through the running Toga app. It is installed on this PC as bleak 3.1.0, in `bleak/backends/android/` | **yes, natively**: Briefcase fetches Java 17 and the Android SDK itself |
| Kivy + bleak (python-for-android / Buildozer) | yes | bleak's p4android backend; its docs say it "has not been fully tested" | no: Buildozer needs Linux, so WSL on Windows |
| Flet | yes | no bleak backend for Flet's Android runtime. BLE would have to be written by hand through pyjnius | yes |

Toga wins on the hard part: one Bluetooth library (bleak) on both platforms, with an Android backend made for this packager, and an Android build that runs on this Windows PC without WSL.

Toga has costs, so the app works around them:
- **No secondary windows on a phone.** The MATLAB app's Tuning, Motors and IMU calibration windows are tabs here, on the desktop too.
- **No general key events.** Esc and the drive keys are hooked on the Windows window directly.
- **No clipboard API.** On Windows the app uses `clip.exe`.
- **No file pickers on Android.** The phone picks from the app's own folders instead.

Sources checked on 2026-12-04:
- the bleak Android backend docs and the bleak 3.1.0 source on this PC;
- Toga's docs on canvas, dialogs, windows, commands and tables;
- Briefcase's Android and configuration docs.

## Layout

```
src/biped_app/
  protocol.py     UUIDs, line re-assembly, telemetry / joint lines (SPEC.md section 6)
  blelink.py      the Bluetooth link (bleak; its own asyncio thread; 40 ms write spacing)
  simlink.py      the simulated robot: a line-by-line port of SimLink.m (same rules as the firmware)
  controller.py   the app's logic (ControllerApp.m without the UI): keep-alive, replies, Tuning, wiring, Motors,
                  servo zeros, Tests tab runner, firmware update, Robot view pose, session log
  recorder.py     flight recorder: decode, download with re-asks, spectrum, CSV files (RecorderTab.m)
  triallog.py     trial log (TrialLogTab.m)        walkseq.py   walk sequences: language and runner (WalkSeqTab.m)
  robotview.py    kinematics, gait plans, foot-tab margins, view state (RobotView.m)
  imucal.py       IMU calibration steps (ImuCalWindow.m)    ota.py  LZSS, CRC-32, arduino-cli build
  params.py       constant descriptions and the config.h export    testlist.py  the Tests tab's list
  paths.py        folders: in the repository the app uses pc_controller/ itself (logs, sequences, zeros file)
  core.py         puts it together            ui/  the Toga screens (app.py) and a canvas painter
  resources/      copies the phone needs: sequences, the Bd48 gait plan (tools/sync_resources.py refreshes them)
  resources/biped_app.ico, .png  the window icon
icons/            the app icon: the team's cartoon biped from the poster logo (biped_cartoon.png, cut out by
                  tools/make_icons.py, which also writes every Windows / Android size; then
                  `briefcase update android --update-resources` before the build)
tests/            the MATLAB checks ported (test_controller, test_teaching, test_walkseq, test_imucal) + test_units
```

## Run it on Windows (desktop)

You need Python 3.12 or later with bleak, numpy and Toga. On this PC, `py -3` is Python 3.12 and has all three (Toga 0.5.7, installed 2026-12-04 with `py -3 -m pip install toga pytest`). From `pc_controller_py`:

```powershell
$env:PYTHONPATH = "src"; py -3 -m biped_app sim
```

```powershell
$env:PYTHONPATH = "src"; py -3 -m biped_app
```

The first starts with the simulated robot. The second connects to "ABC-Biped".

**Only one program can hold the robot's Bluetooth link.** Close the MATLAB app (or press Disconnect there) before connecting from this one.

## Tests

Run these from `pc_controller_py`. Either command works:

```powershell
py -3 tests/run_tests.py
```

```powershell
py -3 -m pytest tests -v
```

The first needs no pytest. The second does; under pytest, all 22 test functions pass (2026-12-04). pytest runs the functions of each file in file order, as the checks build on each other.

Last run on 2026-12-04, all against the simulated robot:

| Module | Checks | Ported from |
|---|---|---|
| `test_controller` | 97 of 97 | `test_controller.m` |
| `test_teaching` | 39 of 39 | `test_teaching.m` |
| `test_walkseq` | 19 of 19 | `test_walkseq.m` |
| `test_imucal` | 21 of 21 | `test_imu_cal.m` |
| `test_units` | 24 of 24 | new |
| `test_ui` | 4 of 4 | new: every screen drawn with the simulated robot, pictures in `tests/ui_shots/` |

Each run writes `tests/results_*.txt`. The real Bluetooth check (no robot of that name: fails cleanly) is skipped unless `BIPED_BLE_TEST=1`, because it uses the PC's radio.

## Build the Android app

Done on this Windows PC; no WSL. On 2026-12-04 all of it ran and the debug APK built. Google's Android SDK licences were accepted on the user's instruction.

1. **Python 3.13 for Windows** from python.org (about 30 MB). It is installed: 3.13.17, per user, not on PATH. A per-user `%LOCALAPPDATA%\py.ini` keeps `py -3` on 3.12, as before. The MATLAB app's Tests tab runs its scripts with `py -3`, and they need 3.12's bleak and numpy. Why 3.13:
   - Briefcase builds the Android app for the Python version it runs under.
   - bleak's Android backend needs Android's `sys.platform == "android"`, which only Python 3.13 and later have.
2. **Briefcase**, in a 3.13 virtual environment:

   ```powershell
   py -3.13 -m venv .venv-android
   ```

   ```powershell
   .venv-android\Scripts\pip install briefcase
   ```

3. **Refresh the phone's copies** of the sequences and the gait plan:

   ```powershell
   py -3 tools\sync_resources.py
   ```

4. **Build:**

   ```powershell
   .venv-android\Scripts\briefcase create android
   ```

   ```powershell
   .venv-android\Scripts\briefcase build android
   ```

   On the first run Briefcase downloads its own Java 17 (about 190 MB) and the Android SDK (2 to 3 GB, depending on the parts) into its data folder under `%LOCALAPPDATA%\BeeWare`.
5. **Install on a phone.** Two ways:
   - Plug the phone in with USB debugging on, then:

     ```powershell
     .venv-android\Scripts\briefcase run android
     ```

   - Or copy the debug APK from `build\biped_app\android\gradle\app\build\outputs\apk\debug\` to the phone.

Allow "Nearby devices" (Bluetooth) when the app asks.

**What the phone cannot do** (also in PARITY.md):
- run the robot tests: they are PC Python scripts;
- compile firmware: that needs arduino-cli;
- run the webcam recorder: a `camera` line in a sequence;
- open arbitrary files: there is no file picker. Sequences come from the app's folder, and recorder files from its log folder;
- use keyboard shortcuts. E-STOP is the red top-bar button.

## On the phone

- **Picking screens:** a "Screen:" drop-down picks the screen, because Android shows at most 5 tabs.
- **Narrow layout:** long rows wrap onto two lines.
- **Simulated robot switch:** the top bar's switch selects the simulated robot. It can only be changed while disconnected, so the app can be tried without the robot.
- **Checking it from the PC:** `tools/phone.py` takes screenshots of a USB-connected phone and taps only while this app is in front. To see the phone layout on the PC instead, set `BIPED_PHONE_LAYOUT=1`.

## Keeping it at parity

When the MATLAB app changes:
1. Read the change in `pc_controller/`.
2. Add or edit the row in PARITY.md.
3. Port the change.
4. Add a check to the matching `tests/*.py` and run the tests.

Two places hold a copy of MATLAB data and must be changed together:
- `testlist.py` copies `testList.m`;
- `resources/` copies `sequences/` and the Bd48 gait plan. `test_units` fails when those copies drift.
