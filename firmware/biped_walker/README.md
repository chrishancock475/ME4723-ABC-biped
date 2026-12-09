# biped_walker: walk / stand firmware for the Team ABC biped

Firmware for the Arduino Nano 33 IoT on the Nano Motor Carrier. It drives the 4 servos (hip and knee
on each leg) and switches between **walking forward** and **standing still** on command, with the
gain-scheduled LQR balance controller from the physics simulation running the whole time.

It is written for the **short light-leg walking design** that walked in simulation:
- legs 75 + 75 mm, rocker R150;
- knee servos at the hips;
- battery hung 110 mm below the hip;
- gait `results_short_ss24`: 50 mm steps, 1.6 s per step.

On the original 100 + 100 mm legs, the simulation shows the robot falling with any controller.

## Files

| File | What it is |
|---|---|
| `biped_walker.ino` | Main loop (200 Hz), commands, safety, calibration |
| `config.h` | **Your robot's settings**: pins, servo zeros and directions, IMU orientation |
| `gait_tables.h` | **Generated** by the simulation: gait plan, 64-phase LQR gain table, constants. Don't edit it by hand. This is the set on the robot: it was designed for the sim-only 75 mm legs |
| `gait_tables_asbuilt.h` | **Generated**, 2026-11-26: the same kind of set designed for the robot as built (100 mm legs). Standing only. Not installed yet: see "Table sets" below |
| `tables.h` | Picks the table set for the build (`GAIT_TABLES` in `config.h`) |
| `Blackbox.h` | Flight recorder: the last 2.56 s of the control loop at 100 Hz, fetched with `bb` (see "Flight recorder" below) |
| `Gait.h` | Walk/stand gait clock, gait-plan lookup and LQR controller: a port of the simulation code |
| `Imu.h` | LSM6DS3 driver (416 Hz) and complementary filter for torso pitch and roll |
| `Servos.h` | Joint angles to servo pulses (direct Nano pins or Motor Carrier headers) |

To regenerate `gait_tables.h` after changing the gait or the controller, run this in MATLAB from `analysis/`. These are the settings used for the current table (2026-11-20): rev G chassis, battery 70 mm, LQR 3.75. LQR 3.75 is the best gain with the servos on the Motor Carrier headers in synchronised 50 Hz frames (carrier firmware 0.3v); see `analysis/results_physics/battery_drop_gaits.md`. The export writes only this sketch's file, so copy it to `../biped_walker_pid/` too. Earlier tables are in `../archive/`.
```matlab
physics_tipover_sim('export', struct('legScale',0.75,'kneeAtHip',true,'thighMass',0.013,'shinMass',0.0225, ...
  'revC',true,'revCLight',true,'revE',true,'revG',true,'ctrlHz',200,'pwmHz',50,'quantDeg',0.09, ...
  'ctrlMode','none','lqrOn',true,'lqrInDeg',3.75,'battDrop',70,'gaitDir','results_bz_70','tag','export_revG_lqr375'))
```

About the current table (2026-11-16):
- Rev E design (313.4 g), input weight 3. Its slowest closed-loop pole is 5.16 1/s.
- In the simulation it gets through the full walk–stop–walk–stop sequence: on the normal floor, on a slick one (friction 0.3), and with slower 4.5 Hz servos.
- The previous table (2026-11-08, from before rev C) is kept in `firmware/archive/gait_tables_2026-11-08/`.

## How walk / stand works

- **Standing still:** the robot stands at the start of double support: both feet down, legs straight, one foot 50 mm ahead of the other.
- **Balance:** the LQR controller runs while it stands too.
- **`w` (walk):** the gait speed ramps smoothly from 0 to full over 1 s, then it walks at 1.6 s per step.
- **`s` (stop):** the robot doesn't stop mid-stride.
  - It picks the next foot landing, keeps walking until close to it, then slows smoothly over the last 0.8 s.
  - It comes to rest exactly as that foot lands, back in the standing pose.
  - This takes 0.8 to 2.4 s after the command.
- **Changing your mind:** a command sent while it is starting or stopping takes effect once that ramp has finished.

## Wiring

1. **Use direct servo signals (the default).** Connect the 4 servo signal wires to Nano pins D2, D3, D4 and D5, in the order left hip, left knee, right hip, right knee. The pins are set in `SERVO_PIN` in `config.h`.
   - **Why not the carrier's SERVO headers:** the carrier's co-processor offers only 22 pulse widths across the whole range, about 7° per step. The simulated robot falls with that (see the results below). `SERVO_BACKEND_CARRIER` is still available for checking wiring.
   - **Check the pins are free:** confirm they aren't used by anything on your carrier.
2. **Power the servos from the servo supply, not from the Nano.** For example, use the carrier SERVO headers' + and − pins with the signal wire moved to the Nano pin. Make sure all grounds are joined.
3. **Optional walk/stand button:** a button between D7 and GND toggles walk and stand. Set `BUTTON_PIN` to −1 if you don't fit one.
4. **Optional wireless control:** a Bluetooth serial module (HC-05/HM-10) on Serial1 (pins 0/1) accepts the same commands.

## Upload

Use the Arduino IDE (board **Arduino NANO 33 IoT**) or arduino-cli:
```bash
arduino-cli compile --fqbn arduino:samd:nano_33_iot biped_walker
```
```bash
arduino-cli upload --fqbn arduino:samd:nano_33_iot -p COM5 biped_walker
```
Replace `COM5` with your port. The sketch needs the ArduinoMotorCarrier, Arduino_BQ24195 (PMIC) and Servo libraries, which are already installed here.

Open the Serial Monitor at 115200 baud with **Newline** line endings.

**Without USB:** once this firmware is on the board (it includes `Ota.h`), later versions can be installed over Bluetooth. In the PC app: **Tuning... > Update firmware...**, pick `biped_walker.ino`. See `pc_controller/README.md`.
- **How it works:** the compressed program is staged at the top of the flash and checked (CRC, unpacked size and CRC, vector table), then copied over the program by a routine running from RAM. The 8 KB bootloader is never touched.
- **Saved control constants:** kept, in the last 2 flash rows. A USB upload still erases them.
- **Size limit:** programs up to about 139 KB.
- **Commands:** `ver` and `ota`, see `Ota.h`.

## First-time calibration (do these in order, robot hanging up)

1. **Servo zeros (`cal`).**
   - **The pose:** `cal` holds the rest pose: knees straight, hips split ±7.5° (`rp_lh` / `rp_rh`). Both hips at q = 0 would crash the foot tabs on rev J (they touch below about 12° apart, which is ±6°).
   - **Check each hip on its own:** move the other hip away first, then set this one straight: `q 2 -15`, `q 0 0` for the left thigh (then back with `q 0 7.5`, `q 2 -7.5`), and `q 0 15`, `q 2 0` for the right. `q` refuses any hip angle that leaves the hips less than 15° apart or crosses them (`err q tabs`). In the CAD model the foot tabs are inside each other up to 12° of split, 3.3 mm apart at 13° and 10.1 mm at 15°, the rest pose. Builds before 2026-11-28 (`6ad5f570` and earlier) only refused below 7°, so on those `q 0 0` with the other hip at −7.5° drives the tabs into each other. `q` also works from the rest pose (HOLD): it enters `cal` first.
   - **Adjust:** nudge each joint with `j <joint> <us>` (for example `j 1 -12`) until that leg is exactly straight.
   - **Save:** `p` prints the `SERVO_ZERO_US` line; paste it into `config.h`.
   - **Joint numbers:** 0 left hip, 1 left knee, 2 right hip, 3 right knee.
   - **Horn position:** fit the horns so the servo sits at mid-travel when the hip is about 13° forward and the knee about 45° bent. The walk uses hip −28° to +53° and knee −90° to 0°.
2. **Directions (`q <joint> <deg>`, still in `cal`).**
   - `q 0 20` must swing the left thigh **forward**. (The webcam check in `docs/SPEC_suspended_motion_validation.md`, test T5, does this for you and measures it.)
   - `q 1 -30` must fold the left shin **backward** (the knee bends the way it does in the gait).
   - If a joint moves the wrong way, flip its `SERVO_DIR` in `config.h`.
   - If 45° commanded isn't 45° on the leg, adjust `SERVO_US_PER_DEG`.
3. **Knee linkage.** If the knee servo is fixed to the torso and drives the shin through a parallelogram linkage, set `KNEE_SERVO_ON_TORSO 1`.
4. **IMU orientation (`o`).** Do this before the robot is allowed to balance; a sign error makes the controller push the robot over instead of catching it.
   1. Send `h` to leave calibration.
   2. Hold the torso **level** (check the chassis with a level) and send `o`.
   3. Tip the torso **forward** (top toward the walking direction) by 20–90°, hold it still, and send `o` again. Laying the robot on its front (90°) is the easiest to do exactly.
      **Or (2026-11-29, when the robot cannot be held exactly level):** stand it roughly upright for step 2, lay it flat on its front and send `o f`. Then the front-down pose is the exact one (forward = straight down there) and the upright reading only fixes the sideways zero.
   4. Paste the printed `IMU_ORIENTATION_SET` / `IMU_AXES` lines into `config.h`.
   5. Check: with telemetry on (`t`), leaning the torso forward must give **positive** pitch.
5. Upload again with the new `config.h`.

The gyro bias is measured automatically at every power-up, so keep the robot still for 2 s after switching on. `g` repeats it.

**Gyro scale on the assembled robot (`gt`).** Each `gt` waits up to 15 s for the robot to be still, then measures one turn of about 90° about a horizontal axis (up to 15 s) and prints `gt <gyro x y z deg> <gravity before x y z> <after x y z>`. The PC app's IMU calibration window (Gyro scale step) sends it repeatedly, sorts the turns onto the sensor axes and sets `gs_x/y/z`, like `test_imu` `c` but without reflashing. The robot does not run its control loop while `gt` waits, so use it locked and not walking.

## PC controller (Bluetooth LE)

The firmware also listens on the Nano 33 IoT's built-in Bluetooth LE: it advertises as **ABC-Biped**, using the Nordic UART Service. The MATLAB app in `../../pc_controller` drives it (see that README).

**The robot powers up LOCKED.** Motion commands (`w`, `b`, `home`) are refused with `err <cmd> locked` until `u` (unlock). This also applies to commands sent over USB.

**Unlocked from the PC:**
- The robot locks itself (finishing the step first) after **3 s** without any message, or as soon as the Bluetooth link drops.
- A fall or `x` also locks it.

**New commands:**
- `u` unlock, `l` lock, `home`, `k` keep-alive;
- `back` (not available yet: stretch goal).

**Replies:** every command now gets `ok <cmd>` or `err <cmd> <reason>`.

The settings are in `config.h` under "PC controller link".

## Rest pose (2026-11-23)

When the robot holds still with balance off (LOCKED at start-up, after `r`, after `h` / the app's Rest button) it holds the **rest pose**: legs straight, one hip 7.5 deg forward and the other 7.5 deg back (`REST_POSE_Q_DEG` in `config.h`). The rocker soles are centred on the hip, so with straight legs each foot's contact is under the hip and the servos carry almost no load (simulation: 0.082 N m of holding torque in total, against 0.103 for the walking start pose). The split is the smallest that keeps the feet's inward tabs apart with margin: they touch at 6 deg and are 10 mm apart at 7.5 deg. With every screw and nut in the CAD (`walker assy revJ rest pose.SLDASM`) there is no interference. `u` / `b` glide from the rest pose to the walking start pose in `rp_t` seconds (1 s) before the balance fades in; `h` glides back. Details: `analysis/results_physics/stand_pose.md`.

## Commands

| Command | What it does |
|---|---|
| `w` | Walk forward (starts balancing first if needed) |
| `s` | Stop: finish the step and stand still, balancing |
| `b` | Balance standing in place |
| `h` (or `rest`) | Balance off and glide into the low-power **rest pose** (if walking, it stops first). The robot also holds the rest pose when it starts up LOCKED and after `r` |
| `x` | **Limp now**: all servos off (emergency) |
| `r` | Reset after a fall or limp: servos back on in the rest pose |
| `t` | Telemetry on/off: 20 Hz CSV (state, gait, tau, speed, pitch, rate, roll, 4 joint angles, 4 balance corrections), for logging and plotting |
| `i` | Status; `?` shows help |
| `bb`, `bb arm`, `bb stop`, `bb get` | Flight recorder: status / record by hand / stop / send the recording (robot locked). See "Flight recorder" |
| `ver` | Program name, size, CRC and build time, and a `tables ...` line naming the table set in the build |
| `cal`, `j`, `q`, `p`, `o`, `g` | Calibration (see above) |
| `plist`, `pget <name>`, `pset <name> <value>` | List / read / change the control constants: `k_scale` (multiplies the whole LQR gain table), `out_max` (correction limit, deg), `srv_wn` / `srv_z` (servo observer model), fall detection, IMU filter, gyro scale, servo zeros, IMU axes, battery scale, keep-alive |
| `psave`, `pload`, `pdef` | Save them in flash (robot locked) / back to the saved values / back to `config.h` |
| `reboot` | Restart the Nano (robot locked); the saved values load again |
| `wig`, `wig <lh\|lk\|rh\|rk> [deg] [s]`, `wig s`, `wig auto <dps>`, `wig ?` | Servo settle (2026-11-29). It stops a servo that hunts (shakes with a constant command). `wig`: each joint 10° away from the pose and back, one after the other, 0.4 s each; **robot lying down or held**, a robot standing free can tip; `r` runs it by itself (`SETTLE_ON_RESET`). `wig s`: the spread move, safe on a robot standing in the rest pose: hips 12° further apart, knees 8° the other way, all together, out and back in 0.7 s; the feet roll outward on their soles and the chassis stays level. **Automatic:** holding the rest pose with the shake meter above 5 deg/s for 1.5 s, the firmware runs the spread move by itself and sends `ev shake`; at most 3 times in a row, 4 s apart, until the meter has been quiet (`SETTLE_AUTO`, `SHAKE_ON_DPS` in `config.h`; `wig auto <dps>` changes the level, `wig auto 0` switches it off, neither is saved). Not while balancing. `wig ?` prints only the state: the shake meter (pitch rate above about 12 Hz, deg/s rms over 0.5 s; quiet 0.1, shaking about 10), the level and the tries |
| `pm`, `pm b1`, `pm b0` | Diagnosis: the carrier's BQ24195 power chip registers 00..0A in hex, then 09 again; `b1` / `b0` switch the servos' 5 V (boost) on / off |
| `fr <us>` | Diagnosis: servo frame period, 10000..39000 (20000 is normal). Not saved |
| `map` | Show which connector each joint's servo is on (C1 = D2 ... C4 = D5) |
| `map <joint> <connector>` | Move a joint to another connector without re-wiring: joint `lh` / `lk` / `rh` / `rk` (or `left hip` ... `right knee`), connector 1-4, e.g. `map rh 1`. The joint that had that connector takes the old one (a swap), so every joint always has its own. Not while balancing. `psave` keeps it; `JOINT_CONNECTOR` in `config.h` is the default |
| `pset rev_<joint> 1` | Reverse one servo's direction (`rev_lh` / `rev_lk` / `rev_rh` / `rev_rk`): + and - swap for that joint in walking, standing and `sa`; the zero stays. `psave` keeps it. The app's Motors window has a Reversed box per servo |
| `pset rest 0/1`, `rp_lh` .. `rp_rk`, `rp_t` | Rest pose on/off, its joint angles [deg] and the glide time [s] (defaults `REST_*` in `config.h`) |
| `center` | Every servo to the middle of its travel (1500 us), ignoring the zeros: the pose for fitting the legs fully extended, straight down. Locks the robot; `h` leaves |
| `center <joint>` | One servo at a time: only that joint (`lh` / `lk` / `rh` / `rk`) goes to 1500 us, on whatever connector `map` gives it. Each call adds a joint; servos not centred yet stay limp, so you can see which motor is which joint. `h` powers them all again. App: Tuning > Center one |

**Without USB (assembled robot):** every command above also works over Bluetooth, and the printout of calibration and tuning commands goes back to the PC. Values saved with `psave` replace `config.h` at every start-up. **A USB upload erases them**, so export them first (PC app: Tuning > Export config.h). The LQR gain table itself (`gait_tables.h`) is too large to send; `k_scale` scales it.

Safety:
- **Fall detection:** pitch beyond 45° or roll beyond 35° for 60 ms means a fall. Walking stops and the servos go limp, which protects the gears; `FALL_GOES_LIMP` changes this.
- **LED:** blinks fast while walking, stays on while balancing, and blinks slowly otherwise.

## Start side, contact hold and step sequencer (2026-12-04, not yet run on the robot)

Plan: `docs/PLAN_continuous_walking.html`. All settings are live constants (`pset`, `pget`), off or unchanged by default.

- **`start_r`** (default `START_RIGHT_FOOT_AHEAD` in `config.h`, now 1): 1 = the robot stands RIGHT foot ahead after switch-on and after `r` from LIMP / FALLEN, so its first step stands on the right leg; 0 = left foot ahead. Change it with the robot in the air: `x`, `pset start_r 0`, `r`. `home` still means left foot ahead.
- **Contact hold** (`ch_on 1`): while both feet are down in a standing pose and the robot is still, the knee trim moves until the front foot's contact `s = -3.49 x (ch_qs + k_trim - pitch)` mm reads `ch_tl` (left foot ahead) or `ch_tr` (right foot ahead). The law of the PC's contact rounds (`first_walk.py --contact-target`), run continuously: `ch_k` 0.2 /s, at most `ch_r` 0.2 deg/s, k_trim within ±4. It replaces the knee auto-trim (`s_trim`) while on. `pget ch_s` = the contact now.
- **Step sequencer** (`w N`, N = 1..50): settle (contact within `ch_tol` and pitch rate under `sq_rate` for `sq_hold` s; longer than `sq_to` ends the sequence standing), lean to `sq_lean` over 0.5 s, walk, stop request after `sq_ws` s, lean to `sq_lout` once the roll has moved `sq_lift` deg (the foot is off), halt at `stop_ph`, balance `sq_land` s, finish move (`fin_s`), next. `sq_phl` / `sq_phr` set `phi_scale` for steps on the left / right leg (-1 = keep). Events: `ev seq step <n> <L|R>`, `ev seq landed <n>`, `ev seq done <n>`, `ev seq fail settle <n>`, `ev seq fail stopped <n>`. `s`, `l`, `h`, a fall or the keep-alive lock end it.
- Build with table set 18: 147,260 bytes (USB install only; over the ~139 KB Bluetooth-update limit).

## Flight recorder (2026-11-26)

Bluetooth telemetry is 10 Hz, about 0.4 s late, and carries no balance corrections. A fall takes 0.7 s. So the firmware keeps the last **2.56 s at 100 Hz** in RAM (256 samples, 7.2 KB), and the PC fetches it afterwards.

- **Each sample:** the robot's clock, IMU pitch, pitch rate and roll, the four commanded joint angles, the four balance corrections, the robot state, the gait clock, the balance fade and the gait phase. `Blackbox.h` has the byte layout.
- **It starts** from empty when the robot starts balancing (`u`, or `b` from the rest pose).
- **It stops** 0.5 s after the robot leaves the balancing state: a fall, `x` or `h`. A lock while the robot keeps balancing (keep-alive lost) does not stop it, so a later fall is still caught.
- **The next unlock clears it.** Fetch the recording before unlocking again.
- **By hand:** `bb arm` records the robot as it is (for a pose held with the balance off); `bb stop` ends it.
- **Fetching:** `bb get` with the robot locked; telemetry pauses meanwhile. `bb get <from> <n> <gap ms>` sends part of it and sets the gap between Bluetooth packets (20–200 ms, default 70). Measured for all 256 samples: 39 s at 70 ms, 19 s at 30 ms, 16 s at 20 ms, with no lost lines. `bb_fetch.py` uses 30 ms.
- **PC side:** `py -3 pc_controller/tests/bb_fetch.py` writes a CSV with the same first columns as the simulation's `trace.csv`, and asks again for samples lost on the way. `stand_test.py` runs it after every run. `bb_fetch.py --selftest` checks the decoder without a robot.

**Checked 2026-11-26 on the Nano alone (on USB power, out of the carrier), after a Bluetooth update to build `17f76920`:** a hand-started recording downloads complete and identical at all three gaps, samples are 10 ms apart (9–11), and the worst control tick is 3.31 ms without recording and 3.43 ms with it, with no overruns. `lt` now also answers over Bluetooth.

**Checked the same evening on the assembled robot** (Nano on the carrier, battery 4.08 V, standing locked in the rest pose): worst control tick 2.65 ms without recording and 2.77 ms with it (5 ms available), no overruns; 256 samples download complete in 18 s at the 30 ms gap; the recorded joints read ±7.47° for the ±7.5° rest pose and the pitch −4.35° ± 0.01°.

**Not yet checked:** a recording of the robot actually balancing or falling. Without a carrier the firmware falls back to the stock 7° servo steps, so the joint angles in the bench recording are the coarse values (hips +11.0° / −14.5° for the ±7.5° rest pose); with carrier firmware 0.3v they are 1 µs steps.

## Gyro rate filter (2026-11-27, on the robot)

The servos and legs have a lightly damped mode near 27 to 30 Hz. The balance controller's rate feedback passed it straight into the joint commands: on 2026-11-26 the recorder showed the left knee commanded ±16° at 30 Hz while the robot "stood" at `k_scale` 0.5. `RateFilter.h` puts a notch and a 2nd-order low-pass on the gyro pitch rate before the controller uses it.

| Parameter | Default (`config.h`) | Meaning |
|---|---|---|
| `rate_lp` | 8 Hz (`RATE_LP_HZ`) | Low-pass cutoff; 0 switches it off |
| `notch_f` | 28 Hz (`RATE_NOTCH_HZ`) | Notch centre; 0 switches it off |
| `notch_q` | 2.5 (`RATE_NOTCH_Q`) | Notch sharpness |

- **Effect on the rate signal:** at 27 to 30 Hz it drops from about 0.5 to about 0.01 of its size. The balance motion near 1 Hz passes unchanged, with 11° of extra lag (22° at 2 Hz).
- **All three are live:** `pset rate_lp 0` and `pset notch_f 0` give back the old behaviour, so the two can be compared on the robot without another update.
- **The recorder still stores the raw gyro rate,** so a recording shows the vibration itself, and the corrections show what reached the commands.
- Size with the filter: 132.8 KB. `sinf` / `cosf` would have cost 5 KB more, so the coefficients use short series.

## Table sets (2026-11-26)

| `GAIT_TABLES` | File | Designed for | Use |
|---|---|---|---|
| 0 | `gait_tables.h` | Sim-only short legs (75 mm, 318 g), gait `results_bz_70`, input weight 3.75 | What the robot has run since 2026-11-20. On the printed 100 mm legs its balance is too stiff: the simulation shows a wobble that grows at `k_scale` 1 |
| 1 (default, on the robot since 2026-11-27) | `gait_tables_asbuilt.h` | The robot as built (100 mm legs, knee servos on the thighs, 371 g model mass), gait `results_light`, input weight 2 | **Standing only.** `w` and `home` reply `err ... standing_only_tables`, because no gait walks on these legs in the simulation yet |
| 2 | `gait_tables_asbuilt_smooth.h` | The same model and standing pose as 1, gains re-tuned in the simulation: input weight 3, contact weight 20 mm | **Standing only, not yet tried on the robot.** In the sim it settles a push as fast as set 1 with 2.6 times less gyro noise in the joints (`analysis/results_physics/stand_tuning.md`) |
| 3 | `gait_tables_walk_S13.h` | The robot as built, balanced gait `S13` (`analysis/make_balanced_gait.m`: 44 mm steps, 5.8 s each), input weight 3, contact weight 20 mm | **Walking set. DO NOT RUN IT ON THE ROBOT.** It walks in the simulation, but the simulation lets the legs pass through each other. With the hips as loose as measured, the swing foot goes through the standing foot's inward tab for most of the walk; with stiff hips the tabs still meet nose to tail at the landings (`analysis/check_leg_contact.py`, `analysis/results_physics/walk_tuning.md` section 9). `w` is allowed in this build. It was on the Nano for 15 minutes on 2026-11-27 (17:23 to 17:38, `b4421dcc`, locked, out of the carrier); nothing was run. Builds to 132.9 KB |

- Build another set without editing `config.h`: `arduino-cli compile --fqbn arduino:samd:nano_33_iot --build-property "compiler.cpp.extra_flags=-DGAIT_TABLES=0" firmware/biped_walker`.
- Set 3 stands with the left hip at −0.6° and its knee 6.2° forward, the right hip at −9.3° and its knee at −1.6° (the middle of the gait's two-foot phase): the two tabs are then nose to tail, about 2 mm apart. Its gait cycle is 11.6 s, so the test scripts take `--cycle-s` (`first_walk.py`, `smv_ble.py`; default 11.6, 3.2 for the older sets).
- The firmware's playback of set 3 (256 samples, cubic) stays within 0.19° of the path the simulation used (checked 2026-11-27).
- Set 1's standing pose is hips +8.3° / −6.0° (the short-leg set stands at +14.5° / −4.6°).
- In the simulation it stands at 1×, 1.5× and 2× gain with servos of 4.5, 7 and 10 Hz (`analysis/results_physics/asbuilt_100mm_legs.md`). That simulation does not yet reproduce the robot's fall of 2026-11-25, so these margins are not proven. It goes on the robot only through the floor test spec (`docs/SPEC_floor_balance_and_walk_validation.md`).
- Export command, from `analysis/`:

```matlab
physics_tipover_sim('export', struct('revC',true,'revCLight',true,'revE',true,'revG',true,'battDrop',70, ...
  'ctrlHz',200,'pwmHz',50,'quantDeg',0.09,'ctrlMode','none','lqrOn',true,'gaitDir','results_light','lqrInDeg',2, ...
  'exportTo','gait_tables_asbuilt.h','exportStandOnly',true,'tag','export_asbuilt_light_l200'))
```

- **Bluetooth after a fall (2026-11-30, NOT yet on the Nano):** the firmware never switched Bluetooth off at a fall: fallen, limp and locked it keeps the link, sends telemetry and answers `bb get`. The two downloads that broke off that evening (23:02, 23:03) broke off because the BOARD RESTARTED about 11 and 14 s after the fall (the robot's clock was at zero 2.4 s after the last packet, both times); what restarted it is not known (power switch, brown-out or reset pin). So it now reports it: the start-up text and `i` say why it last restarted, and after the PC's first line of each connection it sends `ev up <seconds since start> <power_on|brown_out|reset_pin|watchdog|software>`. A fall also sends one line at once, `ev fall <pitch 0.1 deg> <roll 0.1 deg> <pitch rate deg/s> <gait time ms> <clock mode> <uptime s>`, so the key numbers reach the PC even if the 15 s recorder download does not. After a disconnect it starts advertising again explicitly. The recorder is in RAM: a restart still loses it, so do not switch the robot off until the download has finished. Size with `-DGAIT_TABLES=11`: 140,740 bytes (+704).
- **On the Nano since 2026-11-29 01:45:** set 1 with the gyro calibration that rejects motion. `ver biped_walker 136176 0863b9f6`, USB upload with the Nano out of the carrier. The 2 s gyro calibration (switch-on, `g`) compares its two halves: gyro means within 1.5 deg/s per axis, gravity within 0.03 g per axis, no mean above 8 deg/s. If not, the robot was moving: the bias it had is kept, `g` answers `err g moving`, and after a rejected switch-on calibration `i` and `wig ?` say `gyro NOT calibrated`. `u` and `b` then run the calibration first (2 s, robot standing still) and are refused with `gyro_moving` if it moves again. `u` / `b` now give the real reason word of a refusal (`imu_not_calibrated`, `no_imu`, `reset_first`, `calibrating`, `settling`, `gyro_moving`). Checked on the bare Nano on USB, turned by hand: 29 calibrations lying still all accepted; `g` while turning: `err g moving`; restart while turning: `gyro NOT calibrated`; then `u` lying still: calibrated, unlocked, pitch −4.4°, roll −0.2°. Not exercised: `u` refused while moving; a shaking servo during the calibration. The line below is the build before it.
- **On the Nano since 2026-11-29 01:20:** set 1 with the automatic servo settle and the spread move (`wig s`, `wig auto`). `ver biped_walker 135012 ece349aa`, USB upload with the Nano out of the carrier. Checked on the robot: lying down, `wig s` moves the hips to +19.5° / −19.5° and the knees to −8° / +8° and back, and a forced trigger fires after 1.57 s, three times, then stops; standing free, two spread moves left the pitch within +0.5..+4.1° and the roll within +0.1..+4.6°, no tip; with a real shake (27.3 deg/s after the one-foot stand, robot standing free) the automatic settle fired 1.6 s after it was switched on and one move brought it to 0.2 deg/s. One trial. **After switch-on keep the robot still for the first seconds:** the gyro calibrates then; moved during it, the robot read 29° pitch and 20° roll while standing upright, until `g` (gyro calibration, robot still) put it right. The line below is the build before it.
- **On the Nano since 2026-11-29 00:50:** set 1 with the servo settle move and the shake meter (`wig`, run by `r` too; `SETTLE_ON_RESET` in `config.h`) and the two diagnosis commands `pm` and `fr`. `ver biped_walker 134160 676a9575`, USB upload with the Nano out of the carrier. Checked on the robot lying on its back (flight recorder): `wig` and `x` then `r` each move the left hip to +17.5°, the left knee to −10°, the right hip to −17.5°, the right knee to −10° and back, 0.4 s each, one after the other; `u` is refused while it runs (its reply carries the reason `no_imu`, which is wrong; the printed line says why). Not tested: whether it stops a shake (no servo was shaking), and the move on a robot standing free. Builds between this and the line below, the same night: `bea34b50` (Bluetooth, `pm`) and `495f8a3b` (USB, `pm` and `fr`).
- **On the Nano since 2026-11-28 22:38:** set 1 with two changes: hip zeros 1389 / 1417 (were 1478 / 1328; `config.h`) and the `q` guard at 15° (was 7°). `ver biped_walker 132068 b09a32df`, USB upload with the Nano out of the carrier. Read back: zeros 1389 / 1533 / 1417 / 1511, LOCKED, `ori 1`, `k_scale 1`, nothing saved; `q 0 0` from the rest pose is refused, `q 2 -15` then `q 0 0` is accepted. Not yet run on the robot. The line below is the build before it.
Sizes with the gyro rate filter (no backup gain table): 132.8 KB with set 0, 132.0 KB with set 1. **On the Nano since 2026-11-27 00:10: set 1** (`ver biped_walker 131956 f961f401`, uploaded over USB with the Nano out of the carrier; `ver` also prints `tables light legScale 1.00 lqr 2.00 stand-only`). **On the Nano since 2026-11-27 17:38: set 1 again, rebuilt** (`ver biped_walker 131956 6ad5f570`; the same tables and size as `f961f401`, a new build; USB upload with the Nano out of the carrier; boot check: LOCKED, `ori 1`, `k_scale 1`, `fall_p 45`, `fall_r 35`). `config.h` defaults to set 1, so a plain build gives what is on the robot; `-DGAIT_TABLES=0` builds the old set. The Bluetooth update limit is about 139 KB.

## What has been checked, and what hasn't

**Compiled:** compiles for the Nano 33 IoT with both servo backends (28% flash, 15% RAM).

**Simulated** with the gait clock and controller from this firmware (3D physics model, `physics_tipover_sim('startstop')` / `('stopsweep')`). The runs use 200 Hz control, servo pulses refreshed at 50 Hz, and 0.1° servo steps:
- the full sequence: stand, walk, stop, stand, walk again, stop, stand;
- stop commands at 8 points across the gait cycle;
- variants: slippery floor, slower or faster servos than the controller assumes, and the carrier's 7° servo steps.

| Simulation case | Result |
|---|---|
| Full sequence, firmware settings (`ss_fw`) | **Stays up**: walks 391 + 384 mm, stops twice, stands still |
| Same, walking started at 1 s or 3 s instead of 2 s | **Stays up** both times |
| Same, slippery floor (friction 0.3) | **Stays up** |
| Same, servos slower than the controller assumes (4.5 Hz vs 6 Hz) | **Stays up** |
| Same, shorter slow-down (0.25 s of gait) | **Stays up** |
| Stop command at 8 points across the gait cycle (`sweep_fw`) | **8 of 8 end standing**, 0.9–2.1 s after the command |
| Same sweep, idealised continuous controller (`sweep_cont`) | **8 of 8 end standing** |
| Longer slow-down (0.6 s of gait) | Stops fine, but falls in the second walk |
| Servos faster than the controller assumes (8 Hz vs 6 Hz) | **Falls** while walking, before any stop |
| Idealised continuous controller, full sequence | **Falls** at the first stop, but the walk was already failing by then (stalled and turned 77°) |
| Carrier SERVO headers (about 7° per step) | **Falls** within 1 s of starting to walk |
| Standing at mid double support instead of its start | Stands, but the next walk falls; this is why it stands at the start |

The stop and start logic works. The walk itself sits in a narrow tuning window: small changes in the servo response or in the starting state can still tip it over. That's the main risk on hardware.

The results are in `analysis/results_physics/ss_*` and `sweep_*`, with plots (`physics_startstop.png`) and an animation (`ss_fw/physics_startstop.gif`).

**Not tested on hardware.**
- The simulation assumes the servos follow their commands like a 6 Hz second-order system with about 0.12 N·m available.
- The real servos will differ, and the touchdown torque spikes in the simulation exceed what micro servos can deliver.
- Expect to tune on the robot. The first things to look at:
  - the sign of every joint and of the IMU pitch;
  - whether the servos actually track the gait (watch with telemetry);
  - `lqrInDeg` (the controller's effort) in the simulation, then re-export the tables.

## Floor slope (`fl`, 2026-12-06; not yet proven on the robot)

The contact hold works out where the front sole touches the floor from the sole's angle to gravity. On a floor that
slopes, the sole touches 3.49 mm per degree of slope away from there, so the hold parks the robot off its tabs.

| Command / parameter | What it does |
|---|---|
| `fl a`, turn the robot 180° on the spot, `fl b` | Robot locked and still in the rest pose. Learns the rest pose's own reading on a level floor (`rest_p`, `rest_r`; valid until the servo zeros change) and the slope of this spot |
| `fl` | One reading on any spot: slope = rest-pose reading − `rest_p` / `rest_r` |
| `fl 0` | Floor taken as level (`fl_p` 0, `fl_r` 0): the firmware behaves exactly as before |
| `fl_p` [deg] | Fore-aft slope under the robot as it faces now, + = the floor falls away ahead |
| `fl_k` (default 1) | Knee trim preset at the unlock: both shins back by `fl_k` x `fl_p` degrees as the robot leaves the rest pose, so the stance is right when the balance comes on. The standing trim and the contact hold carry on from there. This is the part the simulation supports (batches fl1, fl2) |
| `fl_ch` (0 or 1, default 0) | 1 = the contact hold uses the pitch measured from the floor. No help in the simulation |
| `fl_r` [deg] | Sideways slope. Reported only: the robot has no joint that acts sideways |
| `fl_bal` (0 to 1.5, default 0) | Share of `fl_p` the balance takes as its upright: 0 = plumb, 1 = square to the floor |

The slope belongs to the spot and the direction the robot faces: measure again after moving or turning it. None of the
seven parameters is saved unless `psave` is sent; a USB upload erases saved parameters.
