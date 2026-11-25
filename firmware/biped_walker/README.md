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
| `gait_tables.h` | **Generated** by the simulation: gait plan, 64-phase LQR gain table, constants. Don't edit it by hand |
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
   - **The pose:** `cal` holds the rest pose: knees straight, hips split ±7.5° (`rp_lh` / `rp_rh`). Both hips at q = 0 would crash the foot tabs on rev J (they touch below 6° apart).
   - **Check each hip on its own:** `q 0 0` puts the left thigh straight down (the right one stays 7.5° back), then `q 0 7.5`, `q 2 0`. `q` refuses any hip angle that leaves the hips less than 7° apart or crosses them (`err q tabs`). `q` also works from the rest pose (HOLD): it enters `cal` first.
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
| `cal`, `j`, `q`, `p`, `o`, `g` | Calibration (see above) |
| `plist`, `pget <name>`, `pset <name> <value>` | List / read / change the control constants: `k_scale` (multiplies the whole LQR gain table), `out_max` (correction limit, deg), `srv_wn` / `srv_z` (servo observer model), fall detection, IMU filter, gyro scale, servo zeros, IMU axes, battery scale, keep-alive |
| `psave`, `pload`, `pdef` | Save them in flash (robot locked) / back to the saved values / back to `config.h` |
| `reboot` | Restart the Nano (robot locked); the saved values load again |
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
