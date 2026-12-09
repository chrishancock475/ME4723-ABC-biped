// config.h - settings for YOUR robot. Everything that depends on how the robot was built is here.
// The calibration commands (see README.md) print replacement lines for the values marked [CAL].
#pragma once
#include <Arduino.h>

// ---------------------------------------------------------------- servo output
// SERVO_BACKEND_DIRECT : Nano 33 IoT pins + the Servo library (1 us steps = about 0.1 deg). RECOMMENDED.
// SERVO_BACKEND_CARRIER: the Nano Motor Carrier's SERVO1-4 headers. The carrier's co-processor only
//                        offers 22 pulse widths over the whole range (about 7 deg per step), which is too
//                        coarse for the balance controller (the simulation falls with it). Use it only to
//                        check wiring and the stand pose.
#define SERVO_BACKEND_DIRECT  1
#define SERVO_BACKEND_CARRIER 2
#define SERVO_BACKEND_CARRIER_US 3       // carrier SERVO1-4 headers with the custom carrier firmware 0.2u (firmware/carrier_d11):
                                         // 1 us pulses like the direct pins; falls back to the stock 7 deg steps if the carrier runs
                                         // stock firmware. DEFAULT since 2026-11-20: the servos are plugged into the carrier.
#define CARRIER_SEND_MS 20               // carrier backends: at most one I2C servo update per servo every 20 ms (50 Hz)
#define CARRIER_FRAME_US 20000          // carrier firmware 0.3s: one synchronised 4-servo frame every 20 ms (50 Hz servo frames)
#define CARRIER_I2C_HZ 400000          // carrier firmware 0.3v: I2C clock (IMU, PMIC and carrier share the bus). The 400 kHz hang seen
                                        // first was carrier firmware 0.3s (fixed in 0.3t+); 400 kHz soak-tested 2026-11-20. It cuts the
                                        // worst control tick from 5.5 to 2.7 ms (IMU 1.8 -> 0.8 ms, servo frame 2.1 -> 1.4 ms).
#ifndef SERVO_BACKEND                 // a test build can pick the carrier: -DSERVO_BACKEND=2
#define SERVO_BACKEND SERVO_BACKEND_CARRIER_US
#endif

// Joint order everywhere: 0 left hip, 1 left knee, 2 right hip, 3 right knee.
// Direct backend: Nano pins carrying the servo signal wires (any digital pins work on the SAMD21).
// Power the servos from the 5-6 V servo supply, NOT from the Nano; join the grounds.
const uint8_t SERVO_PIN[4] = {2, 3, 4, 5};
// Carrier backend: the carrier header (1-4) behind each connector.
const uint8_t CARRIER_HEADER[4] = {1, 2, 3, 4};
// Which connector (1-4: connector k = SERVO_PIN[k-1], i.e. C1 = D2 ... C4 = D5) each joint is plugged into, in joint
// order. Change it without re-wiring or USB: "map <joint> <connector>" (for example "map rh 1"), then psave.
// 2026-11-25: as plugged on the assembled robot (found with the webcam probe): right hip on C1, right knee on C3,
// left hip on C2, left knee on C4.
const uint8_t JOINT_CONNECTOR[4] = {2, 4, 1, 3};

// Servo calibration [CAL]. Joint angle q follows the team convention:
//   hip  q: thigh from straight down, + = thigh swung forward
//   knee q: shin relative to the thigh, + = shin swung forward (the gait folds the knee to negative q)
// pulse [us] = SERVO_ZERO_US + SERVO_DIR * (servo angle in deg) * SERVO_US_PER_DEG
// SERVO_ZERO_US = pulse that puts that joint at q = 0 (leg hanging straight down, knee straight).
// The walk uses hip -28..+53 deg and knee -90..0 deg, so fit the horns with the servo at its centre
// (1500 us) when the hip is about +13 deg forward and the knee about 45 deg bent. Then the zeros are
// near the defaults below and every joint keeps margin to the servo's end stops.
// 2026-11-25: the knee horns on the assembled robot are fitted with the knee STRAIGHT at the servo centre, not
// 45 deg bent (checked by sweeping each knee with sa and the webcam), so the knee zeros are 1500. Cost: the walk's
// deepest knee bend (-90 deg) needs 500 us and is clipped at SERVO_MIN_US / MAX_US, i.e. about -85.5 deg.
// Refitting each shin 3 spline teeth bent and going back to {.., 2000, .., 1000} restores the full range.
// Zeros = the pulses at which each leg hangs straight down: found 2026-11-25 by stepping each joint 1 deg at a time
// until the webcam saw the thigh and shin vertical (pc_controller/tests/straighten_leg.py), both legs fitted.
// 2026-11-28: hip zeros changed from 1478 / 1328 to 1389 / 1417 (both thighs 8 deg further forward). After the legs
// were refitted with the hip supports and thighs 104-D the robot stood leaning back 11 deg in the rest pose; with both
// hips shifted together until the torso stood level (pc_controller/tests/hip_offset_test.py, IMU pitch -10.9 -> -2.0)
// it stands at -2.5 deg with the balance on. Found with the IMU, not with the camera on the legs: measure the zeros again
// (straighten_leg.py) the next time the legs are fitted. The knee zeros are as before.
// 2026-11-29 13:54: zeros set by hand in the PC app's Servo zeros tab (each leg put straight down by eye, robot held):
// {1389, 1533, 1417, 1511} -> {1458, 1555, 1308, 1467} = left hip 6.2 deg back, left knee 2.0 deg forward, right hip
// 9.8 deg back, right knee 4.0 deg forward. The hips are back near the values from before 2026-11-28, so the rest
// pose may lean back again as it did then (11 deg): check the standing pitch before balancing.
// 2026-11-29 14:55: right hip set again in the app, 1308 -> 1275 (3.0 deg further back); the other three as at 13:54.
// HIP_BACK_DEG (2026-11-29 evening, user: "shift the chassis center of mass forward ... so that the robot does not fall
// backwards during the step"): both thighs are set this many degrees BACK from their measured zeros, so the chassis and its
// weight sit further forward over the feet in every pose. Every one-leg attempt on the loose robot fell backward toward the
// lifted leg; in the simulation (batch e5) the step that falls with 3 deg of joint play stands with the thighs 4 deg back,
// for the 47 and the 40 mm step at gain 1.0 and 1.3 (2 deg back: stands with 2 deg of play, not always with 3).
// It is a trial offset, not a calibration. Since 20:55 the same evening it is NOT in the zeros any more (user: "enact the
// 4deg shift another way so I can still manually zero the robot out with the matlab app and have the rest pose at
// equilibrium"): it is parameter hip_back, applied to the hip pulses only while the robot is in its walking pose
// (balancing / walking), faded in and out with the glide from and to the rest pose, and off in calibration, so
// "leg straight" in the app is straight and the zeros below are the measured ones. 0 = off.
// 21:00: DEFAULT 0. On from the unlock (4 and 2 deg) the robot tipped FORWARD on two feet before any step, three times in
// three; the trials bring it in from the PC after the walk command (first_walk.py --back-walk / --back-auto).
#define HIP_BACK_DEG 0.0f
// 2026-11-30 14:57: set again in the app (pc_controller/zeros_for_firmware.txt): left hip
// -110 us (9.9 deg forward), left knee +110 us (9.9 deg forward), right hip -77 us (6.9 deg back), right knee unchanged.
const float SERVO_ZERO_US[4] = {1293, 1467, 1187, 1478};   // 2026-12-06 15:09 app (pc_controller/zeros_for_firmware.txt), set after the left-leg part was refitted and the robot fell forward at unlock: against the master {1315, 1467, 1198, 1489} left hip -22 us (2.0 deg forward), right hip -11 us (1.0 deg back), right knee -11 us (1.0 deg forward); before: {1304, 1467, 1187, 1480} 2026-12-06 12:17, right knee 1480 found by the stand test (standing trim +0.58 as in the good runs; 1500 gave -1.0, 1467 gave +1.4); before: app 2026-12-06 12:05: right knee -33 us = 3.0 deg forward against {1304, 1467, 1187, 1500}, which was: app 2026-12-06 10:10, after three falls in step 1 (09:55 to 10:00): left hip -11 us (1.0 deg forward), right hip -11 us (1.0 deg back), right knee +11 us (1.0 deg back) against {1315, 1467, 1198, 1489}, which was: app 2026-12-05 22:17: right knee +22 us = 2.0 deg back against {1315, 1467, 1198, 1467}, which was: app 2026-12-03 10:59, after the left hip servo was replaced (it broke) and the offset shins 105-L / 111-B were fitted: left hip +33 us = 3.0 deg back against {1282, 1467, 1198, 1467} set in the app that morning. 2026-12-02 21:29 to 2026-12-03: {1282, 1467, 1209, 1489} (right hip +11 us = 1.0 deg forward, right knee +22 us = 2.0 deg back). 2026-12-01 16:54 to 2026-12-02: {1282, 1467, 1198, 1467}; 2026-11-30 14:57 to 2026-12-01: {1348, 1665, 1198, 1467}; 2026-11-29 14:55 to 2026-11-30: {1458, 1555, 1275, 1467}; 13:54 on 2026-11-29: {1458, 1555, 1308, 1467}; before 2026-11-29: {1389, 1533, 1417, 1511}; before 2026-11-28: {1478, 1533, 1328, 1511}
const int8_t SERVO_DIR[4] = {-1, +1, +1, -1};      // 2026-11-25: left hip reversed (webcam); right leg reversed (its morning
                                                   // webcam test assumed the wrong facing, so its signs were flipped)
const float SERVO_US_PER_DEG = 2000.0f / 180.0f;   // 500-2500 us = 180 deg (check: command +-45 deg)
const float SERVO_MIN_US = 550, SERVO_MAX_US = 2450;

// Rest pose: held whenever the robot holds still with balance off (LOCKED at start-up, after r, h / the app's Rest).
// Team joint angles [deg] {left hip, left knee, right hip, right knee}: legs straight, split just enough that the feet's
// inward tabs pass each other (chosen with physics_tipover_sim('standpose'), see analysis/results_physics/stand_pose.md).
// Straight legs on the hip-centred rocker soles put each foot's contact under the hip, so the servos hold almost no load.
// Unlock / b glide to the walking start pose in REST_MOVE_S before balancing. Params rest, rp_lh..rp_rk, rp_t.
#define REST_ON 1
const float REST_POSE_Q_DEG[4] = {7.5f, 0, -7.5f, 0};   // 2026-11-25: back to +-7.5 (10.1 mm in CAD) after the right leg direction fix
// (For 20 minutes on 2026-12-04 this was {-7.5, 0, 7.5, 0}, program da37a468: the rest pose alone swapped. The legs then
// passed each other at every unlock and the battery sagged to 3.36 V there. Replaced by START_RIGHT_FOOT_AHEAD.)
// 2026-12-04, FOR NOW (user: "start the walking pose in the new pose. I want you to focus on the right foot balance and not
// have to walk a step first"): 1 = after switch-on, a reset or a fall the robot stands in the MIRRORED pose, right foot ahead
// (gait time STAND_PHASE0 + GAIT_TS), in the rest pose and in the walking pose alike, so the first step stands on the RIGHT
// leg. The rest pose above is then used with the legs swapped (as after any odd number of steps). 0 = left foot ahead.
// The `home` command still means the left-foot-ahead pose.
#define START_RIGHT_FOOT_AHEAD 1
const float REST_MOVE_S = 1.0f;
// Unlock glide (rest pose -> walking pose): the balance starts to fade in when this share of the glide is still to go
// (1 = from the start, 0 = only after the glide, as it was until 2026-12-04). See biped_walker.ino, ST_RUN.
#define GLIDE_BAL_FROM 0.5f

// Knee drive. 0: the knee servo turns WITH the thigh (servo on the knee, or on the thigh next to the hip
// with a 1:1 push-rod) -> servo angle = knee angle. 1: the knee servo is fixed to the TORSO and drives
// the shin through a parallelogram linkage -> servo angle = hip + knee (shin angle to the torso).
#define KNEE_SERVO_ON_TORSO 0

// Joint limits [deg] applied to every command (the plan uses hip -28..+53, knee -90..0, and the balance
// controller adds up to +-25 deg on top).
const float Q_MIN_DEG[4] = {-50, -110, -50, -110};
const float Q_MAX_DEG[4] = { 75,   15,  75,   15};

// ---------------------------------------------------------------- IMU (LSM6DS3 on the Nano 33 IoT)
// Robot axes expressed in IMU (sensor) axes [CAL]: rows = robot forward, robot up, robot left.
// Run the IMU orientation calibration ('o' command) and paste the printed lines here.
// Until IMU_ORIENTATION_SET is 1 the robot refuses to balance or walk (a wrong sign pushes it over).
// Measured 2026-11-25 on the assembled robot (rev J chassis, replacement Nano) with the PC app's IMU calibration window:
// level, then laid on its front (90 deg); check passed (pitch +89.7 lying on its front, ~0 standing).
#define IMU_ORIENTATION_SET 1
// Pitch trim [deg], parameter p_trim: taken off the IMU pitch before the BALANCE uses it (telemetry and the fall
// detection keep the true pitch). The gain tables are designed on a model that stands at pitch 0 in the start pose;
// the robot stands at about +3.5 there (2026-11-29). Left untrimmed, the balance pulls the robot back toward 0 as
// soon as it is on one foot, the contact runs off the rear end of the foot's tab and it falls backward toward the
// lifted leg (first walk, 2026-11-29 15:01). Set it to the pitch the robot reads standing in the start pose with
// the balance off (stand_test.py --k-scale 0). 0 until that is measured.
#define PITCH_TRIM_DEG 0.0f
// STANDING AUTO-TRIM (2026-11-30): while the robot stands with the balance fully on and no walk asked for, both knee
// zeros are moved at STAND_TRIM_GAIN x pitch [deg/s per deg] until the standing pitch is 0, and stay there for the walk
// (parameters s_trim = the gain, 0 = off; k_trim = the trim found). In the simulation (batch w1, gait K20, feet as
// built) it finds knee zero errors of 3 and 5 deg exactly and the walk then survives them; hip zero errors are only
// partly covered (one measurement, all of it put on the knees). NOT yet tried on the robot.
// 2026-11-30 15:05: DEFAULT 0 (OFF). On the robot at 1.5 it took the forward lean left by the unlock (+6 deg for a second) for a
// zero error, moved both shins several degrees within a second and threw the robot backward. Do not turn it on as it is.
#define STAND_TRIM_GAIN 0.0f
#define STAND_TRIM_MAX_DEG 6.0f
// Checked 2026-11-25 evening with the robot held in the air and tilted by hand: toes-down reads + pitch (a flipped
// version read -52 deg toes-down, so these original axes are the right ones).
// 2026-11-29: forward re-measured with the robot lying FLAT ON ITS FRONT, servos limp (the user: the robot cannot be
// guaranteed level standing up, but it lies flat on its front). With the axes of 2026-11-25 it read pitch 89.3 and
// roll -7.9 there (5 s, steady), so forward was 0.7 deg off. Forward is now exactly straight down in that pose; up is
// the old up with its part along the new forward removed (no upright reading taken: the sideways zero is as before).
// Pitch now reads 0.7 deg more than before. Before: {0.0154, -0.9994, -0.0308}, {-0.0181, -0.0311, 0.9994},
// {0.9997, 0.0148, 0.0186}.
// 2026-11-29 14:xx, second reading, taken with the Nano seated in the carrier and the gyro calibrated (g): with the
// axes above (first reading: {0.0139, -0.9990, -0.0430}, {-0.0179, -0.0433, 0.9989}, {0.9997, 0.0131, 0.0185}) the robot
// read pitch 90.33, roll -133 lying on its front = 0.33 deg past in pitch and 0.34 deg sideways. Installed over
// Bluetooth so the Nano is not reseated. The first reading was taken without checking the gyro calibration.
const float IMU_AXES[3][3] = {
  {0.0078f, -0.9993f, -0.0374f},   // forward
  {-0.0179f, -0.0376f, 0.9991f},   // up
  {0.9998f, 0.0071f, 0.0182f},     // left  (= up x forward)
};
// Gyro calibration [CAL] from test_imu 'c' (2026-11-14, this board, LSM6DSOX, 28.7 degC): per-axis scale (90-degree
// turns vs gravity, 2 turns per axis, pairs agree within 0.4 %). The bias is re-measured at every start-up; the
// values here are for reference only.
const float GYRO_SCALE[3] = {1.0168f, 0.9864f, 1.0027f};
const float GYRO_BIAS_DPS[3] = {0.601f, -0.184f, 0.229f};
const float IMU_ACC_TAU = 1.0f;       // complementary filter: accelerometer correction time constant [s]
const uint32_t I2C_CLOCK = 100000;    // 400000 also works if the Motor Carrier tolerates it

// ---------------------------------------------------------------- Motor Carrier
// 1: start the Nano Motor Carrier (power path, battery boost) and ping it so its watchdog stays happy.
#define USE_MOTOR_CARRIER 1
#define CARRIER_BOOST_MODE 1          // PMIC boost on, as in Servo2_Sweep_MotorCarrier.ino

// ---------------------------------------------------------------- control and safety
const float CTRL_HZ = 200.0f;         // control loop rate (the simulation used 200 Hz with 50 Hz servo pulses)
const float BALANCE_FADE_S = 0.5f;    // balance corrections fade in over this time
// Gyro pitch-rate filter before the balance controller (RateFilter.h; params rate_lp, notch_f, notch_q; 0 = off).
// 2026-11-27: against the 27-30 Hz mode of the servos and legs that the rate feedback was driving.
const float RATE_LP_HZ = 8.0f;        // 2nd-order low-pass cutoff [Hz]
const float RATE_NOTCH_HZ = 28.0f;    // notch centre [Hz]
const float RATE_NOTCH_Q = 2.5f;      // notch sharpness (2.5: at least 3x down from 26 to 30 Hz)
const float FALL_PITCH_DEG = 45.0f;   // fall detection
const float FALL_ROLL_DEG = 35.0f;
const float FALL_TIME_S = 0.06f;
#define FALL_GOES_LIMP 1              // 1: servos go limp after a fall (protects the gears), 0: hold the pose
#define SETTLE_ON_RESET 1             // 1: r (reset after a fall or e-stop) also runs the servo settle move (wig): each joint
                                      // 10 deg away and back, 1.6 s in all. It stops a servo that started hunting (2026-11-29)
#define SETTLE_AUTO 1                 // 1: while holding the rest pose, a servo shake (shake meter above SHAKE_ON_DPS for 1.5 s)
#define SHAKE_ON_DPS 5.0f             // starts the spread settle move by itself, at most 3 times in a row. wig auto <dps> / wig auto 0
const float GYRO_CAL_S = 2.0f;        // gyro bias averaging at start-up (keep the robot still)

// ---------------------------------------------------------------- PC controller link (pc_controller/SPEC.md)
#define USE_BLE 1                     // built-in Bluetooth LE, Nordic UART Service
#define BLE_NAME "ABC-Biped"
const uint32_t KEEPALIVE_TIMEOUT_MS = 3000;   // unlocked from the PC + nothing heard for this long -> stop and lock
// 0 leaves the backup LQR gain table (lqr_alt.h, k_set 1, 10 KB) out, so the program is small enough for a
// Bluetooth (OTA) update next to the running one (2026-11-25: left-leg tests can't use USB). k_set 1 then uses the
// main table. Set 1 for USB builds that need the backup gains.
#define USE_LQR_BACKUP 0
// Gait plan + LQR gain set (tables.h): 0 = gait_tables.h (short-leg design, on the robot since 2026-11-20),
// 1 = gait_tables_asbuilt.h (designed for the printed 100 mm legs; standing only: w and home are refused).
// 2 = gait_tables_asbuilt_smooth.h: set 1 re-tuned in the simulation for smoother joints; not yet tried on the robot.
// 3 = gait_tables_walk_S13.h: walking set for the printed 100 mm legs (balanced gait S13, 5.8 s per step).
//     DO NOT RUN IT ON THE ROBOT. It walks in the simulation, but the simulation lets the legs pass through each other:
//     with the hips as loose as measured, the swing foot goes through the standing foot's inward tab
//     (analysis/check_leg_contact.py, analysis/results_physics/walk_tuning.md section 9).
// Sets 1 to 3 need USE_LQR_BACKUP 0. Build another set with -DGAIT_TABLES=0, =2 or =3.
// 2026-11-27: default 1 = what is on the robot. The robot stands with it (balance off, 0.5 and 1.0); with set 0 it fell.
//     (Set 3 was on the Nano from 17:23 to 17:38 that day, locked and out of the carrier; nothing was run with it.)
#ifndef GAIT_TABLES
#define GAIT_TABLES 1
#endif
const uint32_t BLE_TELE_MS = 100;             // telemetry line to the PC every 100 ms (10 Hz)
const float BATT_RAW_PER_V = 236.0f;          // Motor Carrier battery reading per volt (Arduino's example);
                                              // check against a multimeter (spec acceptance test 8)

// Optional push button between this pin and GND: press = toggle walk / stand. -1 = no button.
const int BUTTON_PIN = 7;
#define AUTO_BALANCE_ON_BOOT 0        // 1: start balancing (standing) right after start-up

const uint32_t SERIAL_BAUD = 115200;  // USB serial
// 1: also accept commands / print on Serial1 (pins 0/1) for an external HC-05 / HM-10 module. Leave 0 when nothing is
// fitted there: on the bench the board read its own Serial1 output back as commands (an endless "unknown command" storm).
// The built-in Bluetooth LE (USE_BLE) replaces the external module.
#define USE_SERIAL1 0
