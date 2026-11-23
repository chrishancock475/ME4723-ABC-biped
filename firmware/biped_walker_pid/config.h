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
const uint8_t JOINT_CONNECTOR[4] = {1, 2, 3, 4};

// Servo calibration [CAL]. Joint angle q follows the team convention:
//   hip  q: thigh from straight down, + = thigh swung forward
//   knee q: shin relative to the thigh, + = shin swung forward (the gait folds the knee to negative q)
// pulse [us] = SERVO_ZERO_US + SERVO_DIR * (servo angle in deg) * SERVO_US_PER_DEG
// SERVO_ZERO_US = pulse that puts that joint at q = 0 (leg hanging straight down, knee straight).
// The walk uses hip -28..+53 deg and knee -90..0 deg, so fit the horns with the servo at its centre
// (1500 us) when the hip is about +13 deg forward and the knee about 45 deg bent. Then the zeros are
// near the defaults below and every joint keeps margin to the servo's end stops.
const float SERVO_ZERO_US[4] = {1361, 2000, 1639, 1000};
const int8_t SERVO_DIR[4] = {+1, +1, -1, -1};      // the right-side servos are mounted mirrored
const float SERVO_US_PER_DEG = 2000.0f / 180.0f;   // 500-2500 us = 180 deg (check: command +-45 deg)
const float SERVO_MIN_US = 550, SERVO_MAX_US = 2450;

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
#define IMU_ORIENTATION_SET 0
const float IMU_AXES[3][3] = {
  {1, 0, 0},   // forward
  {0, 0, 1},   // up
  {0, -1, 0},  // left  (= up x forward)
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
const float FALL_PITCH_DEG = 45.0f;   // fall detection
const float FALL_ROLL_DEG = 35.0f;
const float FALL_TIME_S = 0.06f;
#define FALL_GOES_LIMP 1              // 1: servos go limp after a fall (protects the gears), 0: hold the pose
const float GYRO_CAL_S = 2.0f;        // gyro bias averaging at start-up (keep the robot still)

// ---------------------------------------------------------------- PID balance gains
// From the simulation (analysis/results_physics/pid_final/PID_README.md). Units: rad of joint correction per
// rad of torso pitch (KP), per rad*s of integrated pitch (KI), per rad/s of pitch rate (KD); [hip, knee];
// simulation joint coordinates th (pitch > 0 = torso leaning forward). Tune live with kp / ki / kd (README),
// then paste the line printed by k here.
// Rev E (2026-11-16, analysis/results_physics/revE_tuning_status.md): KP = 0.9 x the rev D value. It passes the
// nominal start/stop in the simulation, but KP x0.85 / x0.95, KD x0.8 / x1.2 and friction 0.3 all fall:
// this PID has almost no margin on rev E. The LQR walker (biped_walker) is the recommended controller.
// Rev D value: {-0.11205f, 0.00054f}.
const float PID_KP[2] = {-0.100845f, 0.000486f};
const float PID_KI[2] = {-0.0036f, -0.0034f};
const float PID_KD[2] = {-0.1035f, 0.1883f};
const float PID_I_MAX_DEG = 10.0f;    // anti-windup: the integral term alone never exceeds this
const float PID_OUT_MAX_DEG = 25.0f;  // correction limit per joint
#define PID_LEGS_FLOOR 0              // 0: correct the stance leg only (tested). 1: every leg on the floor (fell in the sim)

// ---------------------------------------------------------------- PC controller link (pc_controller/SPEC.md)
#define USE_BLE 1                     // built-in Bluetooth LE, Nordic UART Service
#define BLE_NAME "ABC-Biped"
const uint32_t KEEPALIVE_TIMEOUT_MS = 3000;   // unlocked from the PC + nothing heard for this long -> stop and lock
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
