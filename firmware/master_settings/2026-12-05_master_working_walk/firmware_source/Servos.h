// Servos.h - joint angles -> servo pulses, for either backend (see config.h).
#pragma once
#include <Arduino.h>
#include "config.h"
#include "tables.h"
#if SERVO_BACKEND == SERVO_BACKEND_DIRECT
#include <Servo.h>
#endif
#if USE_MOTOR_CARRIER || SERVO_BACKEND != SERVO_BACKEND_DIRECT
#include <ArduinoMotorCarrier.h>
#endif

class Joints {
 public:
  float zeroUs[4];
  // which servo connector (1-4) each joint is plugged into; changeable at run time (map command, Params.h).
  // Connector k = SERVO_PIN[k-1] (direct backend) or carrier header CARRIER_HEADER[k-1]. Zero / direction stay with the joint.
  uint32_t conn[4] = {JOINT_CONNECTOR[0], JOINT_CONNECTOR[1], JOINT_CONNECTOR[2], JOINT_CONNECTOR[3]};
  bool attached = false;     // true only while ALL four servos are powered (see setPowered for some of them)
  uint8_t onMask = 0;        // bit j set = joint j's servo is powered
  bool carrierUs = false;    // carrier backends: the carrier runs firmware 0.2u (microsecond pulses); set in startCarrier()
  uint32_t framePeriodUs = CARRIER_FRAME_US;   // servo frame period; command "fr <us>" changes it for a test (shake diagnosis, 2026-11-28)
  bool carrierSync = false;  // carrier firmware 0.3s: all four servos in one I2C message per frame, which restarts the carrier's
                             // pulse frame (no wait for its own 21.8 ms frame); set in startCarrier()
  // per-joint direction switch (params rev_lh .. rev_rk, the app's Motors window): true = the servo turns the other way
  // from SERVO_DIR in config.h. The zero (the pulse at q = 0) stays where it is; only + and - swap.
  bool rev[4] = {false, false, false, false};
  float dir(int j) const { return rev[j] ? -(float)SERVO_DIR[j] : (float)SERVO_DIR[j]; }
  float lastUs[4] = {1500, 1500, 1500, 1500};
  float hipBackDeg = 0;      // both thighs this far BACK of the commanded angle [deg] (walking pose only: biped_walker.ino sets it
                             // every tick, 0 in the rest pose and in calibration). It shifts the pulse, not the angle recorded
  float kneeTrimDeg = 0;     // both shins this far BACK of the commanded angle [deg]: the standing auto-trim (biped_walker.ino, s_trim).
                             // Like hipBackDeg it shifts the pulse only, so the balance's observer stays in plan coordinates.
  float zeroEff(int j) const { return zeroUs[j] - dir(j) * ((j == 0 || j == 2) ? hipBackDeg : kneeTrimDeg) * SERVO_US_PER_DEG; }
  float sentTh[4];           // what was actually sent, back in simulation coordinates (after limits/rounding)

  void begin() { for (int j = 0; j < 4; j++) zeroUs[j] = SERVO_ZERO_US[j]; }

  static const char* jointName(int j) { static const char* n[4] = {"left hip", "left knee", "right hip", "right knee"}; return n[j & 3]; }
  // conn[] holds each connector exactly once?
  bool mapValid() const {
    bool used[4] = {false, false, false, false};
    for (int j = 0; j < 4; j++) { if (conn[j] < 1 || conn[j] > 4 || used[conn[j] - 1]) return false; used[conn[j] - 1] = true; }
    return true;
  }
  // put joint j on connector c (1-4); the joint that had c takes j's old connector. Re-attaches the servos if they were on.
  void assign(int j, uint32_t c) {
    uint8_t was = onMask; if (was) detach();
    for (int k = 0; k < 4; k++) if (k != j && conn[k] == c) conn[k] = conn[j];
    conn[j] = c;
    if (was) setPowered(was);
  }
  // after conn[] was loaded / restored: fall back to config.h if it is not a valid map, and re-attach
  void remapped() {
    if (!mapValid()) for (int j = 0; j < 4; j++) conn[j] = JOINT_CONNECTOR[j];
    if (onMask) { uint8_t m = onMask; detach(); setPowered(m); }
  }
  String connectorName(int j) const {
#if SERVO_BACKEND == SERVO_BACKEND_DIRECT
    return String("C") + conn[j] + " (D" + SERVO_PIN[conn[j] - 1] + ")";
#else
    return String("C") + conn[j] + " (SERVO" + CARRIER_HEADER[conn[j] - 1] + ")";
#endif
  }

  // every servo to the same raw pulse (centre of travel = 1500 us), ignoring zeros / directions / joint limits
  void writeRawUs(float us) {
    for (int j = 0; j < 4; j++) lastUs[j] = output(j, constrain(us, SERVO_MIN_US, SERVO_MAX_US));
    for (int j = 0; j < 4; j++) sentTh[j] = thFromQ(j, (lastUs[j] - zeroUs[j]) / (dir(j) * SERVO_US_PER_DEG) * DEG_TO_RAD);
    sendFrame();
  }

  // each servo to its own raw pulse (us[j]), ignoring zeros / directions / joint limits (manual motor control)
  void writeRawEach(const float us[4]) {
    for (int j = 0; j < 4; j++) lastUs[j] = output(j, constrain(us[j], SERVO_MIN_US, SERVO_MAX_US));
    for (int j = 0; j < 4; j++) sentTh[j] = thFromQ(j, (lastUs[j] - zeroUs[j]) / (dir(j) * SERVO_US_PER_DEG) * DEG_TO_RAD);
    sendFrame();
  }

  // team joint angle q [rad] <-> simulation coordinate th [rad]
  static float qFromTh(int j, float th) { return TH_CAD[j] - th; }
  static float thFromQ(int j, float q) { return TH_CAD[j] - q; }

  // command all four joints with simulation coordinates th[4]
  void writeTh(const float th[4]) {
    float q[4];
    for (int j = 0; j < 4; j++) q[j] = qFromTh(j, th[j]);
    writeQ(q);
  }

  // command all four joints with team joint angles q[4] [rad]; records what was actually sent
  void writeQ(const float qIn[4]) {
    float q[4];
    for (int j = 0; j < 4; j++) q[j] = constrain(qIn[j], Q_MIN_DEG[j] * DEG_TO_RAD, Q_MAX_DEG[j] * DEG_TO_RAD);
    for (int j = 0; j < 4; j++) {
      float servoDeg = q[j] * RAD_TO_DEG;
#if KNEE_SERVO_ON_TORSO
      if (j == 1 || j == 3) servoDeg += q[j - 1] * RAD_TO_DEG;
#endif
      float us = zeroEff(j) + dir(j) * servoDeg * SERVO_US_PER_DEG;
      us = constrain(us, SERVO_MIN_US, SERVO_MAX_US);
      us = output(j, us);
      lastUs[j] = us;
    }
    // convert the pulses actually sent back to joint angles, for the servo observer
    for (int j = 0; j < 4; j++) {
      float servoDeg = (lastUs[j] - zeroEff(j)) / (dir(j) * SERVO_US_PER_DEG);
      float qj = servoDeg * DEG_TO_RAD;
#if KNEE_SERVO_ON_TORSO
      if (j == 1 || j == 3) qj -= (lastUs[j - 1] - zeroEff(j - 1)) / (dir(j - 1) * SERVO_US_PER_DEG) * DEG_TO_RAD;
#endif
      sentTh[j] = thFromQ(j, qj);
    }
    sendFrame();
  }

  void attach() { setPowered(0xF); }
  void detach() { setPowered(0); }
  // power only the joints in mask (bit j = joint j); the others go limp. Used to centre the servos one at a time.
  void setPowered(uint8_t mask) {
    mask &= 0xF;
    for (int j = 0; j < 4; j++) {
      bool want = mask >> j & 1, was = onMask >> j & 1;
#if SERVO_BACKEND == SERVO_BACKEND_DIRECT
      if (want && !sv[j].attached()) { sv[j].attach(SERVO_PIN[conn[j] - 1], 500, 2500); sv[j].writeMicroseconds((int)lastUs[j]); delay(150); }
      if (!want) sv[j].detach();
#else
      if (want && !was) lastAngle[j] = -1;            // resend (the connector may have changed); output() starts the pulses
      if (!want) { carrierServo(j).detach(); frameUs[CARRIER_HEADER[conn[j] - 1] - 1] = -1; }
#endif
      (void)was;
    }
    onMask = mask; attached = mask == 0xF;
  }

 private:
#if SERVO_BACKEND == SERVO_BACKEND_DIRECT
  Servo sv[4];
  void sendFrame() {}
  float output(int j, float us) {
    int v = (int)lroundf(us);
    if (onMask >> j & 1) sv[j].writeMicroseconds(v);
    return (float)v;
  }
#else
  // carrierSync: every CARRIER_FRAME_US, one I2C message (command 0x1D, carrier firmware 0.3s) with the four widths in
  // header order; the carrier sets them and restarts its pulse frame, so the servos get them within the transfer.
  void sendFrame() {
    if (!carrierSync || micros() - lastFrameUs < framePeriodUs - 1000) return;   // -1 ms: 5 ms control ticks
    lastFrameUs = micros();
    Wire.beginTransmission(0x66);
    Wire.write((uint8_t)0x1D); Wire.write((uint8_t)0);
    Wire.write((const uint8_t*)frameUs, 8);
    Wire.endTransmission();
  }
  mc::ServoMotor& carrierServo(int j) {
    switch (CARRIER_HEADER[conn[j] - 1]) { case 1: return servo1; case 2: return servo2; case 3: return servo3; default: return servo4; }
  }
  int lastAngle[4] = {-1, -1, -1, -1};   // last value sent: degrees (stock carrier) or microseconds (carrierUs)
  int16_t frameUs[4] = {0, 0, 0, 0};    // carrierSync: width per carrier header for the next frame (0 unchanged, -1 off)
  uint32_t lastFrameUs = 0;
  uint32_t lastSendMs[4] = {0, 0, 0, 0};
  // carrierUs (custom carrier firmware 0.2u, firmware/carrier_d11): the pulse width in whole microseconds, sent as a
  // servo duty > 255. The carrier refreshes its servos every 21.8 ms, so each servo is sent at most every
  // CARRIER_SEND_MS (I2C load). Stock carrier firmware: whole degrees 0..180 mapped onto 22 pulse widths (0.55..2.2 ms).
  float output(int j, float us) {
    if (carrierSync) {
      int v = (int)lroundf(us);
      frameUs[CARRIER_HEADER[conn[j] - 1] - 1] = (onMask >> j & 1) ? (int16_t)v : (int16_t)-1;
      return (float)v;
    }
    if (carrierUs) {
      int v = (int)lroundf(us);
      if ((onMask >> j & 1) && v != lastAngle[j] && millis() - lastSendMs[j] >= CARRIER_SEND_MS) {
        mc::setData(SET_PWM_DUTY_CYCLE_SERVO, (uint8_t)(CARRIER_HEADER[conn[j] - 1] - 1), v);
        lastAngle[j] = v; lastSendMs[j] = millis();
      }
      return (float)v;
    }
    int a = (int)lroundf(90.0f + (us - 1500.0f) / SERVO_US_PER_DEG);
    a = constrain(a, 0, 180);
    int duty = map(a, 0, 180, 7, 28);                      // what the carrier really outputs
    int aEff = map(duty, 7, 28, 0, 180);
    if ((onMask >> j & 1) && a != lastAngle[j]) { carrierServo(j).setAngle(a); lastAngle[j] = a; }
    return 1500.0f + (aEff - 90) * SERVO_US_PER_DEG;
  }
#endif
};
