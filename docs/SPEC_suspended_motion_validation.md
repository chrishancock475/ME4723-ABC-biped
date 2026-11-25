# Spec: suspended motion validation with a webcam

| | |
|---|---|
| Doc | SPEC-SMV-001, rev A (draft), 2026-11-24 |
| Applies to | Walker rev J (chassis 101-J, bracket 102-F, holder 103-C, thigh 104-C, shin 105-C), firmware `biped_walker` with the safe `cal` / `q` (2026-11-24 source, 139,104 B), carrier firmware 0.3v |
| Tools | `pc_controller/tests/`: `smv_run.ps1` (runs each test), `track_joints.py` (webcam), `compare_smv.py` (scoring), `smv_selftest.py`, `air_walk.m` (T10). Quick start: §10. |
| Goal | Prove that every joint moves the right way, by the right amount, at the right time, and that the safety stops work, with the robot hung in the air, **before the first floor walk**. |
| Status | Draft. Items marked **[TBD]** must be settled before the first run. |

## 1. Why this test

The servos have no position feedback. The telemetry angles (`qLh..qRk`) are what the firmware **commands**, not where the leg is. A reversed direction, a wrong horn spline, a swapped wiring channel or a slow or stalled servo can't be seen in the telemetry. The webcam is the only independent measurement of the real joint angles.

With the robot hung in the air:
- a wrong motion can't throw it to the floor;
- the gait can be played with the balance off (`k_scale 0`), so the joints follow the plan exactly and the video can be compared with the plan one to one.

This test does **not** validate the balance controller. In the air the IMU sees an almost fixed chassis, so the LQR correction is close to zero. The balance is validated later on the floor.

## 2. Hazards and the safety requirements

| # | Hazard | Requirement |
|---|---|---|
| H1 | **The foot tabs collide** when both legs are at the same angle. The CAD shows 39 mm of overlap at q = 0, the tabs touch at 6° of split, and they are 10 mm apart at ±7.5°. The servos then stall into each other: heat, stripped gears and a battery current spike. | Never command both legs to the same angle. **Firmware from 2026-11-24:** `cal` and `q` start from the rest pose (±7.5°), and `q` refuses any hip command that leaves the hips < 7° apart or crosses them (`err q tabs`). `smv_run.ps1` adds its own 10° guard and checks for this firmware before it moves anything. **Older firmware: don't use `cal`**: it drives all four joints to q = 0. Only one hip moves at a time, **away** from the other leg. Any stall sound means E-STOP (§2.1). |
| H2 | Pinched fingers: the micro servos give 2.3 kg·cm each, and the legs sweep about 250 mm. | Nobody's hands within the leg sweep (§3.2 keep-out) while the robot is unlocked or holding a pose. Hands go in only after `x` (limp), with the LED off-pattern confirmed. |
| H3 | The robot falls out of the fixture. | Use a rigid clamp on the chassis (§3.1), never a string or a hand. Check the clamp by pulling it before every session. |
| H4 | Leg-to-fixture or leg-to-chassis contact (battery holder, bracket). | Check the clearance at both extremes of the gait in the dry check T3, with the power off and the legs moved by hand. |
| H5 | Li-ion cell: short circuit, over-discharge, heat. | Battery on a fire-safe surface (ceramic tile or metal tray) with nothing flammable within 0.5 m. Never charge unattended. Start each session at ≥ 3.7 V and **stop below 3.4 V** in the telemetry. The `TL…` field is V×100. **[TBD]** confirm the floor with the team's cell-protection decision (FAB-002 item 19). |
| H6 | Runaway on a lost link: the PC crashes or Bluetooth drops. | Keep the firmware keep-alive lock (3 s, BLE-armed). It is tested in T10. Don't raise `ka_ms` above 3000 ms for this test. |
| H7 | Servo overheating from a long hold or stall. | Hold tests ≤ 60 s. Endurance ≤ 5 min. Touch-check the case after each test, with the robot limp: stop if a case is too hot to hold for 3 s (≈ 55 °C). |

### 2.1 Stop rules (anyone can call a stop)

- **Two people at every run.** The **operator** keeps the PC focused on the app, with a finger on the app's E-STOP (or ready to send `x`). The **observer** watches the robot, not the screen.
- **E-STOP (`x`) at once on:** a grinding or stall buzz; a leg touching anything; a joint moving the wrong way; a leg not moving when it should; smoke or a smell; the fixture moving.
- **Last resort:** pull the battery lead (XT30). Keep it reachable.
- After any stop: limp → find the cause → write it in the run log (§8) → `r` only after the cause is fixed.

## 3. Setup

### 3.1 Fixture  **[TBD: design and build; no part number yet]**

- Clamp the chassis (101-J) rigidly with the torso upright. Clamp the chassis sides or top only, **not the legs**, the servo horns or the battery bracket.
- Hang the robot with the feet **≥ 50 mm** above the bench at the lowest point of the gait. The rocker soles must never touch anything.
- **Don't block the side view:** nothing between the camera and the near leg (§3.3).
- Suggested build: a lab stand with a bar clamp on the chassis top lip, or a printed saddle bolted through the M3 holes. A new printed part takes the next free number in `PART_REGISTER.md` (rule: numbers are never reused).
- Optional for T11: a fixture that lets the chassis **pitch** freely about a horizontal axis near the hip. This shows the rocking the gait causes, and brings the IMU and balance into the loop. It is out of scope for rev A.

### 3.2 Keep-out

- Mark a 300 mm circle centred under the hip axis on the bench with tape.
- No hands, cables or tools inside it while the robot is powered and not limp.
- Route the USB cable (if used) along the fixture, away from the legs.

### 3.3 Camera

- **Camera:** the Logi C270 (verified working 2026-11-24; DirectShow index 1 on this PC; index 0 is the built-in camera). Mode: 1280×720 at 30 fps. If 720p drops frames, use 640×480 at 30 fps.
- **Position:** on a tripod or a fixed clamp, lens at hip height, optical axis **perpendicular to the sagittal plane** (side view, within ±5°), ≥ 0.8 m from the robot so the full leg sweep fits with ≥ 15 % margin. Don't move the camera during a session.
- **Lighting:** even, no backlight (no window behind the robot), a plain matt background (a white or black card).
- **Settings:** fix the exposure and focus if the driver allows it (Logitech software or the OpenCV `CAP_PROP_*` controls). Auto-exposure changes the marker colours.

### 3.4 Markers

- Colored, matt, round stickers about 10 mm across, on the side of the **near leg** that faces the camera. The far leg is checked in a second pass with the camera on the other side, or with the robot turned 180° in the fixture.

| Marker | Where | Color (suggested) |
|---|---|---|
| T1, T2 | Chassis side, ≥ 40 mm apart on a vertical line (torso reference) | blue |
| H | On the hip servo axis (horn centre) | green |
| K | On the knee servo axis | yellow |
| F | Shin, 80 mm below the knee on the shin centreline (or on the sole, at the centre of the R200 arc) | red |

- **Scale check:** the hip–knee distance is 100 mm (104-C). Measure H–K in pixels on a still frame. This gives mm/px and checks that the camera is square to the robot: the left and right legs must give the same scale within 2 %.
- **Angles from the markers**, with the torso line T1→T2 as the reference:
  - hip angle = the angle of H→K relative to straight down from the torso line, **positive with the thigh forward**;
  - knee angle = the angle of K→F relative to the H→K line, **positive with the shin forward** (the walk uses −90°…0°: the knee bends backward).
  - This is the firmware convention (`q` command help in `biped_walker.ino`; README calibration step). "Forward" is the walking direction, so mark it on the fixture with an arrow in the camera view.

## 4. Data recording

| Stream | How | Rate |
|---|---|---|
| Video | `track_joints.py record`, started by `smv_run.ps1`: `<base>.mp4` plus `<base>_frames.csv` (PC unix time of every frame). | 30 fps |
| Joint commands, everything sent and received | `smv_run.ps1` over USB: `<base>_serial.log`, one line each `<unix ms> <dir> <text>` (`<` received, `>` sent, `#` note). Telemetry CSV `ms,state,gait,tau,speed,pitch_deg,pitchrate_dps,roll_deg,qLh,qLk,qRh,qRk,duLh,duLk,duRh,duRk`. | 20 Hz |
| BLE side (T10 only) | `air_walk('keepalive')` writes `air_walk_keepalive_<time>.txt` with `t0_unix` (PC clock) and `>` / `<` lines. | |

`<base>` = `pc_controller/tests/logs_cam/smv_<test>_<leg>_<yyyyMMdd_HHmmss>`.

**Time sync:**
- Video and telemetry share the PC clock. Telemetry rows are mapped to it through the firmware `ms` (smallest receive offset), so USB jitter drops out.
- Each run starts with a **sync wiggle** (`smv_run.ps1` does it): the near hip goes 5° away from the other leg and back, twice. `compare_smv.py` cross-correlates the wiggle to find the **total lag** (camera + servo). The servo lag is that minus the camera latency measured with `track_joints.py latency` (§5).

**Files:** `logs_cam/` is ignored by Git (the videos are large). Copy each `<base>_result.md` into the run report (§8), which is committed.

**Both links at once:** the app and `air_walk.m` use Bluetooth; `smv_run.ps1` uses USB. The robot takes one BLE connection: close the app before running `air_walk.m`. With USB plugged in, the robot is powered by both USB and the battery. This is fine for the air test, but battery readings with USB attached are not a load test.

## 5. Analysis

### `track_joints.py` (webcam)

Python 3 + OpenCV + NumPy (installed on this PC; no MATLAB toolbox needed). Subcommands:
- **`pick`:** click T1, T2, H, K, F on a live frame (or `--image`). It samples the colors under your lighting into `smv_markers.json` and warns if two colors are too close.
- **`record`:** writes the MP4, the frame times and `_meta.json`. `--show` gives a live overlay of the markers and angles. It stops after `--seconds`, on q / Esc, or when `smv_run.ps1` writes `<base>.stop_rec`.
- **`analyse <base>`:** finds the markers (HSV threshold, blob centroid; T = the two largest blue blobs, upper one = T1) and computes the angles (§3.4).
  - Writes `<base>_angles.csv`: `frame,unix_s,torso_deg,hip_deg,knee_deg,hk_px,ok,flags`.
  - Rejects a frame when a marker is missing, when a blob is more than 3× its median area, or when H–K is more than 10 % off its median.
  - Prints the rejected fraction and the mm/px scale.
- **`image <photo>`:** the angles of one still and a marked copy (T0).
- **`latency`:** flashes a window that the camera watches. The median delay (camera + display, an upper bound) goes into `logs_cam/camera_latency.json`, which `compare_smv.py` subtracts from the total lag.

**Watchdog (`smv_run.ps1 -Watchdog`):**
- The tracker reads the serial log live and compares the measured angles with the command from 0.15 s earlier.
- If they differ by > 15° for > 0.3 s while the state is RUN or CAL, it writes `<base>.estop`, and `smv_run.ps1` sends `x` at once.
- **Not a replacement for the operator's E-STOP.** Turn it on only after it has run T4–T5 without false trips.

### `compare_smv.py` (scoring)

`py -3 compare_smv.py <base> [--ble-log <air_walk log>]` (`smv_run.ps1` runs it after each test):
1. Maps the telemetry to PC time.
2. Finds the lag from the sync wiggle.
3. Compares the measured angles with the lag-shifted command, inside the test window (`BEGIN` / `END` notes in the log).
4. Writes `<base>_result.md`, a table of metric, value, limit and PASS/FAIL with an overall verdict, and `<base>_plot.png` (commanded vs measured, with the commands sent marked).

| Test | What it scores |
|---|---|
| All | joints inside Q_MIN / Q_MAX; no fall; battery |
| T4 | rest pose error, jitter |
| T5 | direction (slope of measured over commanded steps), worst step error, the other joint stays still (wiring) |
| T6 | `x` to the leg starting to drop |
| T7/T9 | glide duration, overshoot, final pose |
| T8/T11/T12 | RMS, peak, range of motion, bias, servo lag, `s` to standing; T12 also the RMS drift |
| T10 | lock time after the last BLE message |

`smv_selftest.py` checks the whole chain on synthetic video with a known lag. It must say `SELFTEST PASS`, and it does (2026-11-24: lag found within 20 ms, gait RMS 0.8°, a reversed knee caught).

**Accuracy budget:** a marker centroid of ±1 px at about 0.5 mm/px gives about ±0.6° on a 100 mm link. Add the camera tilt and the marker placement, and the target is a **±2° measurement uncertainty**. Check it in T0.

## 6. Test sequence

Run in this order; each test needs the previous one passed. Prerequisites:
- the IMU orientation calibration (`o`, `air_walk('o1')` / `air_walk('o2')`) is done **before** the robot goes into the fixture, because it needs the chassis tipped by hand;
- the wiring map and the directions (`rev_*`) are saved on the robot (`psave`). The USB upload of 2026-11-24 erased them;
- the GYRO_SCALE re-measure on the replacement Nano is done (`test_imu c`).

| ID | Test | Procedure | Pass |
|---|---|---|---|
| T0 | Measurement check | Power off. Set one thigh by hand against a printed protractor at 0°, +30° and −30°; photograph each and run `track_joints.py image <photo>`. Then run `track_joints.py latency` once. | Tracker within ±2° of the protractor; scale check (§3.4) within 2 %; < 5 % frames rejected. |
| T1 | Pre-checks | Fixture pull test; keep-out marked; battery ≥ 3.7 V; `i` status: carrier found, IMU OK, `ori` 1, wiring map and `rev_*` as recorded. `smv_run.ps1` repeats the battery, `ori` and firmware checks itself. | All items OK, written on the run sheet. |
| T2 | Limp hang | `smv_run.ps1 -Test monitor -Seconds 20`; during it, send `x` from the app (or press a key: the runner's E-STOP). | Legs hang freely, no buzz; LED shows the limp pattern. |
| T3 | Dry clearance | Power **off**. Move each leg by hand through the gait extremes (hip −28° to +53°, knee −90° to 0°; README) with the other leg at rest. | No contact with the fixture, chassis, bracket, battery or the other leg. Note the tightest gap. |
| T4 | Rest pose | `smv_run.ps1 -Test t4`: holds the rest pose for 60 s. | Hips at +7.5° / −7.5° ±3°, knees 0° ±3°; jitter (peak to peak, after 1 s) < 1°; no stall sound; foot tabs visibly apart. |
| T5 | Joint direction and range, one joint at a time | `smv_run.ps1 -Test t5` (`q` steps, 2 s each). Hip: the far hip is parked 17.5° further away first, then the near hip goes +5, −5, +15, −15, 0 about its rest angle. Knee: the near hip swings 22.5° away so the shin clears the other foot, then the knee goes −5, −15, −30, +5, 0. | Sign matches the convention (§3.4) for every joint; measured step = commanded ±2°; the other joint stays still (wiring). On a wrong sign: Motors window, Reversed, Save on robot, repeat. |
| T6 | E-STOP timing | `smv_run.ps1 -Test t6`: the near leg is raised 22.5° and bent to −40°, then `x`, then `r` back to rest. | Leg starts to drop ≤ 0.2 s after the `x` (video, camera latency removed); "servos LIMP" reported. |
| T7 | Unlock glide | `smv_run.ps1 -Test t7`: `u` (glide rest → walking start pose, `rp_t` = 1 s), then `h` (glide back = T9), `l`. | Smooth min-jerk motion; ends at the gait start pose ±3°; takes 1.0 ±0.1 s; no overshoot > 2°. |
| T8 | Gait playback, open loop | `smv_run.ps1 -Test t8 [-Cycles 6]`: `pset k_scale 0`, `pset fall_p 60` (not saved), `u`, `w`, n cycles × 3.2 s, `s`, `h`, `pload`, `l`. | Per joint: RMS error ≤ 3°, peak ≤ 6°; servo lag ≤ 60 ms; range of motion within 3° of the plan; no stall sound; telemetry inside Q_MIN/Q_MAX. |
| T9 | Stop and rest | Part of T7 and T8. | `s` → standing ≤ 1.7 s (one 1.6 s step); `h` glides to rest in 1.0 ±0.1 s; `pload` restores k_scale and fall_p (logged with `pget`). |
| T10 | Keep-alive lock | Robot on USB: `smv_run.ps1 -Test monitor -Seconds 60`. Meanwhile, with the PC app closed, run `air_walk('keepalive')` in MATLAB: k_scale 0, unlock and walk 2 cycles over BLE, then silence. Score with `compare_smv.py <base> --ble-log <air_walk_keepalive_*.txt>`. | "LOCKED: no keep-alive" ≤ 3.3 s after the last BLE message; the walk stops at the next landing. |
| T11 | Gait with balance on (in air) | `smv_run.ps1 -Test t11 [-Cycles 3]` (saved k_scale, fall_p 60). | Same limits as T8; `du*` in the telemetry stays small (balance has nothing to correct with the chassis clamped). A large `du` points to an IMU orientation or sign error: fix it before the floor. |
| T12 | Endurance | `smv_run.ps1 -Test t12 [-Cycles 90]` (about 5 min). | No missed steps; RMS at the end within 1° of the start; case temperature OK (H7); battery ≥ 3.4 V (the runner checks every 20 s and stops below `-MinV`); no loosened screws (check each horn screw after). |

**Exit criterion for the floor walk:** T0–T12 all pass on both legs in one session, with no change to the hardware or the saved settings after the run.

## 7. Pass/fail summary

| Metric | Limit | From |
|---|---|---|
| Joint sign | Correct on all 4 joints | T5 |
| Step accuracy | ±2° (small steps) | T5 |
| Gait tracking RMS / peak | ≤ 3° / ≤ 6° | T8, T11, T12 |
| Lag | ≤ 60 ms | T8 |
| Hold jitter | < 1° p-p | T4 |
| E-STOP to limp | ≤ 0.2 s | T6 |
| Keep-alive lock | ≤ 3.3 s | T10 |
| Collisions | None (legs, tabs, chassis, battery, fixture) | T3–T12 |
| Battery | ≥ 3.4 V under load | all |

**[TBD]** with the team: the 3° / 6° tracking limits come from the sim tuning margin, not a measured requirement. Revisit them after the first run.

## 8. Run report (fill in for each session)

```
SMV run report         date ______  operator ______  observer ______
Firmware build ______ (ver)   carrier 0.3v   battery start ___ V  end ___ V
Fixture ______   camera distance ___ m   scale ___ mm/px (L) ___ (R)
Test | leg | result (P/F) | numbers (RMS / peak / lag / time) | log + video file | notes
T0   |     |              |                                   |                  |
...
Stops called (time, reason, fix):
Settings changed (pset / psave):
Decision: ready for floor walk  YES / NO
```

Save the report as `pc_controller/tests/smv_report_<date>.md`, with each test's `<base>_result.md` table pasted in.

## 9. Open items

- **[TBD]** Fixture design and part number (§3.1).
- **[TBD]** Battery floor voltage and cell-protection approach (H5, FAB-002).
- **[TBD]** Confirm the tracking limits (§7).
- **Upload the 2026-11-24 walker firmware** (safe `cal` / `q`), then redo `psave` of the wiring and directions if it goes over USB. `smv_run.ps1` refuses to move the robot on older firmware (`-NoSync` skips the check, for t7 / t8 only).
- The C270 did not open on 2026-11-24 evening (index 1 closed; unplugged or in use?). Check `py -3 watch_motion.py --list` before a session.
- Optional: the pitch-free fixture variant for a closed-loop air test.

## 10. Quick start

```powershell
cd pc_controller\tests
py -3 smv_selftest.py                                  # tools OK?  -> SELFTEST PASS
py -3 track_joints.py pick --camera 1                  # click T1 T2 H K F once per lighting setup
py -3 track_joints.py latency --camera 1               # camera looking at the flashing window
& ".\smv_run.ps1" -Test t4 -Port COM7 -Leg L -Forward right -Show
& ".\smv_run.ps1" -Test t5 -Port COM7 -Leg L -Forward right -Show -Watchdog
& ".\smv_run.ps1" -Test t8 -Port COM7 -Leg L -Forward right -Cycles 6 -Watchdog
```

Any key in the runner's window = E-STOP. The results are `logs_cam\smv_*_result.md` and `_plot.png`. For the right leg, move the camera to the other side and repeat with `-Leg R` (and the matching `-Forward`).
