// Imu.h - LSM6DS3 (Nano 33 IoT on-board IMU) read straight from its registers at 416 Hz, plus a
// complementary filter giving torso pitch and roll.
// Conventions (as in the simulation): pitch > 0 = torso leaning FORWARD, pitch rate > 0 = tipping forward;
// roll > 0 = leaning to the robot's LEFT. Angles are relative to "torso level" (the orientation
// calibration defines level).
#pragma once
#include <Arduino.h>
#include <Wire.h>
#include "config.h"

class Imu {
 public:
  static const uint8_t ADDR = 0x6A;
  float axes[3][3];          // rows: robot forward, up, left in sensor axes
  float gyroBias[3] = {0, 0, 0};
  float gyroScale[3] = {GYRO_SCALE[0], GYRO_SCALE[1], GYRO_SCALE[2]};   // tunable at run time (Params.h)
  float accTau = IMU_ACC_TAU;
  float pitch = 0, roll = 0, pitchRate = 0, rollRate = 0;   // complementary filter output [rad, rad/s]
  float acc[3] = {0, 0, 0}, gyr[3] = {0, 0, 0};            // latest raw, sensor axes [g, rad/s]
  bool ok = false;
  bool gyroCalOk = false;    // a gyro bias measured with the robot still is in use (calibrateGyro)

  bool begin() {
    for (int i = 0; i < 3; i++) for (int j = 0; j < 3; j++) axes[i][j] = IMU_AXES[i][j];
    uint8_t who = read8(0x0F);
    // 0x69 LSM6DS3, 0x6A LSM6DS3TR-C, 0x6C LSM6DSOX (newer Nano 33 IoT boards; same registers and scales as used here)
    if (who != 0x69 && who != 0x6A && who != 0x6C) { ok = false; return false; }
    write8(0x12, 0x44);      // CTRL3_C: block data update, auto-increment
    write8(0x10, 0x68);      // CTRL1_XL: 416 Hz, +-4 g
    write8(0x11, 0x64);      // CTRL2_G : 416 Hz, 500 dps
    delay(50);
    ok = true;
    return true;
  }

  // raw read: 12 bytes from OUTX_L_G (gyro x,y,z then accel x,y,z)
  bool readRaw() {
    Wire.beginTransmission(ADDR); Wire.write(0x22);
    if (Wire.endTransmission(false) != 0) return false;
    if (Wire.requestFrom((int)ADDR, 12) != 12) return false;
    int16_t v[6];
    for (int i = 0; i < 6; i++) { uint8_t lo = Wire.read(), hi = Wire.read(); v[i] = (int16_t)(lo | (hi << 8)); }
    const float gS = 0.0175f * DEG_TO_RAD, aS = 0.000122f;     // 17.5 mdps/LSB, 0.122 mg/LSB
    // per-axis gyro scale from the calibration (config.h GYRO_SCALE); the bias is in the scaled units
    for (int i = 0; i < 3; i++) { gyr[i] = v[i] * gS * gyroScale[i] - gyroBias[i]; acc[i] = v[3 + i] * aS; }
    return true;
  }

  // average the gyro for `seconds` with the robot still; also starts the filter from the accelerometer
  // Returns false, and keeps the bias it had, when the robot was not still (2026-11-29: moved during the start-up
  // calibration, the robot read 29 deg of pitch and 20 deg of roll while standing upright). Still = the two halves of the
  // window agree: gyro means within 1.5 deg/s per axis (a servo shake at 20 to 40 Hz averages out, a turn by hand does
  // not), gravity within 0.03 g per axis (1.7 deg), and no mean above 8 deg/s (the sensor's own offset is 1 to 2).
  bool calibrateGyro(float seconds) {
    float s[2][3] = {{0, 0, 0}, {0, 0, 0}}, a[2][3] = {{0, 0, 0}, {0, 0, 0}}; int n[2] = {0, 0};
    float b0[3] = {gyroBias[0], gyroBias[1], gyroBias[2]};
    gyroBias[0] = gyroBias[1] = gyroBias[2] = 0;
    uint32_t t0 = millis(), T = (uint32_t)(seconds * 1000), dt;
    while ((dt = millis() - t0) < T) {
      if (readRaw()) { int h = dt >= T / 2; for (int i = 0; i < 3; i++) { s[h][i] += gyr[i]; a[h][i] += acc[i]; } n[h]++; }
      delay(3);
    }
    bool still = n[0] > 20 && n[1] > 20;
    float m[3] = {0, 0, 0};
    if (still) for (int i = 0; i < 3; i++) {
      m[i] = (s[0][i] + s[1][i]) / (n[0] + n[1]);
      if (fabsf(s[0][i] / n[0] - s[1][i] / n[1]) > 1.5f * DEG_TO_RAD || fabsf(m[i]) > 8.0f * DEG_TO_RAD ||
          fabsf(a[0][i] / n[0] - a[1][i] / n[1]) > 0.03f) still = false;
    }
    for (int i = 0; i < 3; i++) gyroBias[i] = still ? m[i] : b0[i];
    if (still) gyroCalOk = true;
    readRaw(); pitch = accPitch(); roll = accRoll();
    return still;
  }

  float dot(const float* a, const float* b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
  // tilt from gravity alone. At rest the accelerometer reads +1 g along world-up; leaning forward by p
  // gives a component -sin(p) along the robot's forward axis.
  float accPitch() { return atan2f(-dot(acc, axes[0]), dot(acc, axes[1])); }
  float accRoll()  { return atan2f(-dot(acc, axes[2]), dot(acc, axes[1])); }

  void update(float dt) {
    if (!readRaw()) return;
    pitchRate = dot(gyr, axes[2]);     // rotation about the left axis tips the top forward
    rollRate = -dot(gyr, axes[0]);     // rotation about -forward tips the top to the left
    float k = dt / accTau;
    pitch += pitchRate * dt; pitch += k * (accPitch() - pitch);
    roll += rollRate * dt;   roll += k * (accRoll() - roll);
  }

  // ---- orientation calibration helpers
  void readAccAvg(float out[3], int n) {
    out[0] = out[1] = out[2] = 0; int m = 0;
    for (int i = 0; i < n; i++) { if (readRaw()) { for (int j = 0; j < 3; j++) out[j] += acc[j]; m++; } delay(4); }
    if (m) for (int j = 0; j < 3; j++) out[j] /= m;
  }
  static void normalize(float v[3]) { float n = sqrtf(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]); if (n > 1e-6f) for (int j = 0; j < 3; j++) v[j] /= n; }
  static void cross(const float a[3], const float b[3], float c[3]) {
    c[0] = a[1] * b[2] - a[2] * b[1]; c[1] = a[2] * b[0] - a[0] * b[2]; c[2] = a[0] * b[1] - a[1] * b[0];
  }
  // up = gravity reading with the torso level; tilted = gravity reading with the torso tipped FORWARD
  // (20-40 deg). Builds the forward / up / left axes in sensor coordinates.
  // frontExact (command "o f", 2026-11-29): the second reading was taken with the robot lying FLAT ON ITS FRONT, and
  // that pose is the exact one: forward = -tilted, and the first reading (robot only roughly upright) gives up after
  // its part along forward is taken out. Pitch 0 is then exactly 90 deg from lying on the front.
  bool setAxes(const float upAcc[3], const float tiltedAcc[3], bool frontExact = false) {
    float u[3] = {upAcc[0], upAcc[1], upAcc[2]}; normalize(u);
    float t[3] = {tiltedAcc[0], tiltedAcc[1], tiltedAcc[2]}; normalize(t);
    // leaning forward moves the gravity reading toward -forward: forward = -(t - (t.u)u)
    float d = dot(t, u); float f[3];
    if (frontExact) {
      if (d > 0.5f) return false;                                // less than 60 deg from the first reading: not on its front
      for (int j = 0; j < 3; j++) { f[j] = -t[j]; u[j] += d * f[j]; }
      normalize(u); d = 0;
    }
    for (int j = 0; j < 3; j++) f[j] = -(t[j] - d * u[j]);
    float n = sqrtf(dot(f, f)); if (n < 0.2f) return false;      // tilt too small
    for (int j = 0; j < 3; j++) f[j] /= n;
    float l[3]; cross(u, f, l);
    for (int j = 0; j < 3; j++) { axes[0][j] = f[j]; axes[1][j] = u[j]; axes[2][j] = l[j]; }
    pitch = accPitch(); roll = accRoll();
    return true;
  }

 private:
  uint8_t read8(uint8_t reg) {
    Wire.beginTransmission(ADDR); Wire.write(reg); Wire.endTransmission(false);
    Wire.requestFrom((int)ADDR, 1); return Wire.available() ? Wire.read() : 0;
  }
  void write8(uint8_t reg, uint8_t v) { Wire.beginTransmission(ADDR); Wire.write(reg); Wire.write(v); Wire.endTransmission(); }
};
