// test_imu.ino - bench test of the Arduino Nano 33 IoT's on-board IMU (LSM6DS3 / LSM6DS3TR-C, I2C 0x6A):
// accelerometer and gyroscope. Works with or without the Nano Motor Carrier attached (it never drives a servo).
//
// Open the Serial Monitor at 115200 baud, line ending "Newline", and send one letter:
//   a  run the automatic tests: chip ID, built-in self-test (accel + gyro), still-on-the-table check
//   s  built-in self-test only     r  still-on-the-table check only (noise, gyro bias, 1 g, temperature)
//   f  six-face accelerometer test: turn the board so each of its 6 faces points up in turn (any order)
//   t  gyro vs accelerometer tilt test: tilt the board about 90 deg and hold it, compares the two angles
//   p  stream for the Serial Plotter (ax ay az in g, gx gy gz in dps); any key stops
//   ?  this help
//
// Pass limits: self-test from the LSM6DS3 datasheet (accel 90..1700 mg, gyro 150..700 dps at 2000 dps full scale);
// still checks: |1 g| within 7 %, gyro bias within +-10 dps (datasheet zero-rate level), noise well under the
// datasheet figure x 5; six faces: each axis offset within +-60 mg and scale within 3 % of 1 g.
#include <Wire.h>

const uint8_t ADDR = 0x6A;
// registers
const uint8_t WHO_AM_I = 0x0F, CTRL1_XL = 0x10, CTRL2_G = 0x11, CTRL3_C = 0x12, CTRL5_C = 0x14,
              STATUS_REG = 0x1E, OUT_TEMP_L = 0x20, OUTX_L_G = 0x22, OUTX_L_XL = 0x28;
uint8_t who = 0;

// ------------------------------------------------------------------------------------------- I2C
uint8_t rd8(uint8_t reg) {
  Wire.beginTransmission(ADDR); Wire.write(reg);
  if (Wire.endTransmission(false) != 0) return 0;
  Wire.requestFrom((int)ADDR, 1); return Wire.available() ? Wire.read() : 0;
}
void wr8(uint8_t reg, uint8_t v) { Wire.beginTransmission(ADDR); Wire.write(reg); Wire.write(v); Wire.endTransmission(); }
bool rd3(uint8_t reg, int16_t out[3]) {
  Wire.beginTransmission(ADDR); Wire.write(reg);
  if (Wire.endTransmission(false) != 0) return false;
  if (Wire.requestFrom((int)ADDR, 6) != 6) return false;
  for (int i = 0; i < 3; i++) { uint8_t lo = Wire.read(), hi = Wire.read(); out[i] = (int16_t)(lo | (hi << 8)); }
  return true;
}
// wait for a new sample (STATUS_REG bit: 1 = accel, 2 = gyro), max 200 ms
bool waitReady(uint8_t bit) {
  uint32_t t0 = millis();
  while (millis() - t0 < 200) { if (rd8(STATUS_REG) & bit) return true; delay(1); }
  return false;
}

// ------------------------------------------------------------------------------------------- output helpers
int nPass = 0, nFail = 0;
void result(bool ok, const String& what) { Serial.print(ok ? "  PASS  " : "  FAIL  "); Serial.println(what); if (ok) nPass++; else nFail++; }
String f(float x, int d = 2) { return String(x, d); }
bool keyPressed() { if (Serial.available()) { while (Serial.available()) Serial.read(); return true; } return false; }

// ------------------------------------------------------------------------------------------- normal mode
// 104 Hz, +-4 g (0.122 mg/LSB) and 500 dps (17.5 mdps/LSB): the firmware's ranges at a calmer rate
const float A_S = 0.000122f, G_S = 0.0175f;
void normalMode() { wr8(CTRL5_C, 0x00); wr8(CTRL3_C, 0x44); wr8(CTRL1_XL, 0x48); wr8(CTRL2_G, 0x44); delay(100); }
bool readAG(float a[3], float g[3]) {
  int16_t ra[3], rg[3];
  if (!rd3(OUTX_L_XL, ra) || !rd3(OUTX_L_G, rg)) return false;
  for (int i = 0; i < 3; i++) { a[i] = ra[i] * A_S; g[i] = rg[i] * G_S; }
  return true;
}
float tempC() {
  int16_t t = (int16_t)(rd8(OUT_TEMP_L) | (rd8(OUT_TEMP_L + 1) << 8));
  return 25.0f + t / (who == 0x69 ? 16.0f : 256.0f);     // LSM6DS3: 16 LSB/degC; LSM6DS3TR-C and LSM6DSOX: 256 LSB/degC
}

// ------------------------------------------------------------------------------------------- tests
bool testId() {
  who = rd8(WHO_AM_I);
  // newer Nano 33 IoT boards carry an LSM6DSOX (0x6C): same registers and scales as the LSM6DS3 for everything used here
  bool ok = who == 0x69 || who == 0x6A || who == 0x6C;
  result(ok, String("chip ID 0x") + String(who, HEX) + (who == 0x69 ? " (LSM6DS3)" : who == 0x6A ? " (LSM6DS3TR-C)" : who == 0x6C ? " (LSM6DSOX)" : " - no IMU answering at I2C 0x6A"));
  return ok;
}

// average n fresh samples of one sensor (raw LSB), first sample discarded
void avgRaw(uint8_t reg, uint8_t bit, int n, float out[3]) {
  int16_t v[3]; out[0] = out[1] = out[2] = 0;
  waitReady(bit); rd3(reg, v);
  for (int k = 0; k < n; k++) { waitReady(bit); rd3(reg, v); for (int i = 0; i < 3; i++) out[i] += v[i]; }
  for (int i = 0; i < 3; i++) out[i] /= n;
}

void testSelf() {
  Serial.println("Built-in self-test (keep the board still)");
  // accelerometer: 52 Hz, +-2 g (0.061 mg/LSB); the self-test force adds 90..1700 mg on every axis
  wr8(CTRL2_G, 0x00); wr8(CTRL3_C, 0x44); wr8(CTRL5_C, 0x00); wr8(CTRL1_XL, 0x30); delay(100);
  float off[3], on[3];
  avgRaw(OUTX_L_XL, 0x01, 5, off);
  wr8(CTRL5_C, 0x01); delay(100);
  avgRaw(OUTX_L_XL, 0x01, 5, on);
  wr8(CTRL5_C, 0x00); wr8(CTRL1_XL, 0x00);
  const char* ax = "XYZ";
  float aMin = who == 0x6C ? 50 : 90;                    // datasheet minimum: LSM6DSOX 50 mg, LSM6DS3 90 mg
  for (int i = 0; i < 3; i++) {
    float d = fabsf(on[i] - off[i]) * 0.061f;
    result(d >= aMin && d <= 1700, String("accel self-test ") + ax[i] + ": " + f(d, 0) + " mg (" + f(aMin, 0) + "..1700)");
  }
  // gyroscope: 208 Hz, 2000 dps (70 mdps/LSB); the self-test adds 150..700 dps on every axis
  wr8(CTRL2_G, 0x5C); delay(200);
  avgRaw(OUTX_L_G, 0x02, 5, off);
  wr8(CTRL5_C, 0x04); delay(100);
  avgRaw(OUTX_L_G, 0x02, 5, on);
  wr8(CTRL5_C, 0x00); wr8(CTRL2_G, 0x00);
  for (int i = 0; i < 3; i++) {
    float d = fabsf(on[i] - off[i]) * 0.070f;
    result(d >= 150 && d <= 700, String("gyro self-test ") + ax[i] + ": " + f(d, 0) + " dps (150..700)");
  }
  normalMode();
}

void testRest() {
  Serial.println("Still check: leave the board flat and untouched for 3 s...");
  normalMode();
  const int N = 300;
  double sa[3] = {0}, sa2[3] = {0}, sg[3] = {0}, sg2[3] = {0}; int n = 0;
  for (int k = 0; k < N; k++) {
    float a[3], g[3];
    if (!waitReady(0x03) || !readAG(a, g)) continue;
    for (int i = 0; i < 3; i++) { sa[i] += a[i]; sa2[i] += a[i] * a[i]; sg[i] += g[i]; sg2[i] += g[i] * g[i]; }
    n++;
  }
  if (n < N / 2) { result(false, "too few samples (" + String(n) + ")"); return; }
  float am[3], gm[3], an[3], gn[3];
  for (int i = 0; i < 3; i++) {
    am[i] = sa[i] / n; gm[i] = sg[i] / n;
    an[i] = sqrt(max(0.0, sa2[i] / n - am[i] * am[i])); gn[i] = sqrt(max(0.0, sg2[i] / n - gm[i] * gm[i]));
  }
  float mag = sqrtf(am[0] * am[0] + am[1] * am[1] + am[2] * am[2]);
  Serial.println("  accel mean [g]: X " + f(am[0], 3) + "  Y " + f(am[1], 3) + "  Z " + f(am[2], 3));
  result(mag > 0.93f && mag < 1.07f, "gravity magnitude " + f(mag, 3) + " g (0.93..1.07)");
  float anMax = max(an[0], max(an[1], an[2])) * 1000;
  result(anMax < 5.0f, "accel noise (RMS, worst axis) " + f(anMax, 2) + " mg (< 5)");
  bool bOk = fabsf(gm[0]) < 10 && fabsf(gm[1]) < 10 && fabsf(gm[2]) < 10;
  result(bOk, "gyro bias X " + f(gm[0]) + "  Y " + f(gm[1]) + "  Z " + f(gm[2]) + " dps (each within +-10; the firmware removes it at start-up)");
  float gnMax = max(gn[0], max(gn[1], gn[2]));
  result(gnMax < 0.5f, "gyro noise (RMS, worst axis) " + f(gnMax, 3) + " dps (< 0.5)");
  float t = tempC();
  result(t > -10 && t < 70, "temperature " + f(t, 1) + " degC");
}

// six faces: waits until the board is still with one axis near +-1 g, records each new face
void testFaces() {
  Serial.println("Six-face test: put the board down so each face points UP in turn (any order), hold each still ~1 s.");
  Serial.println("Faces: +X, -X, +Y, -Y, +Z (component side up), -Z. Send any key to stop early.");
  normalMode();
  float rec[6][3]; bool got[6] = {false}; int done = 0;
  const char* nm[6] = {"+X", "-X", "+Y", "-Y", "+Z", "-Z"};
  while (done < 6) {
    if (keyPressed()) { Serial.println("  stopped"); return; }
    // 0.6 s window: still if the gyro stays under 3 dps
    float s[3] = {0, 0, 0}; int n = 0; bool still = true;
    for (int k = 0; k < 60; k++) {
      float a[3], g[3];
      if (!waitReady(0x03) || !readAG(a, g)) continue;
      if (fabsf(g[0]) > 3 || fabsf(g[1]) > 3 || fabsf(g[2]) > 3) still = false;
      for (int i = 0; i < 3; i++) s[i] += a[i]; n++;
    }
    if (!still || n < 30) continue;
    for (int i = 0; i < 3; i++) s[i] /= n;
    int ax = 0; for (int i = 1; i < 3; i++) if (fabsf(s[i]) > fabsf(s[ax])) ax = i;
    if (fabsf(s[ax]) < 0.85f) continue;                         // not lying on a face
    int face = 2 * ax + (s[ax] < 0 ? 1 : 0);
    if (got[face]) continue;
    for (int i = 0; i < 3; i++) rec[face][i] = s[i];
    got[face] = true; done++;
    Serial.println("  face " + String(nm[face]) + " up: " + f(s[ax], 3) + " g   (" + String(done) + "/6)");
  }
  const char* ax = "XYZ";
  for (int i = 0; i < 3; i++) {
    float up = rec[2 * i][i], dn = rec[2 * i + 1][i];
    float offs = (up + dn) / 2 * 1000, scale = (up - dn) / 2;
    result(fabsf(offs) < 60 && scale > 0.97f && scale < 1.03f,
           String("accel ") + ax[i] + ": offset " + f(offs, 1) + " mg (+-60), scale " + f(scale, 3) + " (0.97..1.03)");
  }
}

// gyro vs accelerometer: integrate the gyro while the board is tilted by about 90 deg; the angle between the
// gravity readings before and after must match the integrated rotation
void testTilt() {
  normalMode();
  Serial.println("Tilt test: hold the board still for 2 s (measuring the gyro bias)...");
  float b[3] = {0, 0, 0}, g0[3] = {0, 0, 0}; int n = 0;
  for (int k = 0; k < 200; k++) { float a[3], g[3]; if (!waitReady(0x03) || !readAG(a, g)) continue; for (int i = 0; i < 3; i++) { b[i] += g[i]; g0[i] += a[i]; } n++; }
  for (int i = 0; i < 3; i++) { b[i] /= n; g0[i] /= n; }
  Serial.println("Now tilt it by about 90 deg in any direction (about 1 s), then hold it still. Waiting...");
  float ang[3] = {0, 0, 0}; uint32_t tLast = micros(); bool moving = false; uint32_t stillSince = 0, t0 = millis();
  while (true) {
    if (keyPressed()) { Serial.println("  stopped"); return; }
    float a[3], g[3]; if (!waitReady(0x03) || !readAG(a, g)) continue;
    uint32_t now = micros(); float dt = (now - tLast) * 1e-6f; tLast = now;
    float w = 0; for (int i = 0; i < 3; i++) { float gi = g[i] - b[i]; ang[i] += gi * dt; w += gi * gi; }
    w = sqrtf(w);
    if (!moving && w > 20) { moving = true; Serial.println("  moving..."); }
    if (moving) { if (w < 2) { if (!stillSince) stillSince = millis(); if (millis() - stillSince > 700) break; } else stillSince = 0; }
    if (!moving && millis() - t0 > 20000) { Serial.println("  no movement seen in 20 s - stopped"); return; }
  }
  float g1[3] = {0, 0, 0}; n = 0;
  for (int k = 0; k < 100; k++) { float a[3], g[3]; if (!waitReady(0x03) || !readAG(a, g)) continue; for (int i = 0; i < 3; i++) g1[i] += a[i]; n++; }
  for (int i = 0; i < 3; i++) g1[i] /= n;
  float d = (g0[0] * g1[0] + g0[1] * g1[1] + g0[2] * g1[2]) /
            (sqrtf(g0[0] * g0[0] + g0[1] * g0[1] + g0[2] * g0[2]) * sqrtf(g1[0] * g1[0] + g1[1] * g1[1] + g1[2] * g1[2]));
  float accAng = acosf(constrain(d, -1.0f, 1.0f)) * RAD_TO_DEG;
  float gyrAng = sqrtf(ang[0] * ang[0] + ang[1] * ang[1] + ang[2] * ang[2]);
  Serial.println("  gyro rotation about X " + f(ang[0], 1) + "  Y " + f(ang[1], 1) + "  Z " + f(ang[2], 1) + " deg");
  if (accAng < 30) { Serial.println("  tilt was only " + f(accAng, 1) + " deg (or about the vertical axis) - tilt further and run t again"); return; }
  float err = fabsf(gyrAng - accAng) / accAng * 100;
  result(err < 8, "tilt: gyro " + f(gyrAng, 1) + " deg vs accelerometer " + f(accAng, 1) + " deg, difference " + f(err, 1) + " % (< 8 %)");
}

// ------------------------------------------------------------------------------------------- gyro calibration
// 1) bias + noise over 10 s still;  2) scale per axis: 90-degree turns about a horizontal axis, gyro angle vs the angle
// the gravity vector turned through. The axis of each turn is found automatically; two turns per axis are averaged.
// Same range as the walker (500 dps, 17.5 mdps/LSB).
bool stillWindow(float b[3], float g0[3], float sec) {      // true if the gyro stays under 2 dps for sec; returns mean accel
  float s[3] = {0, 0, 0}; int n = 0; uint32_t t0 = millis();
  while (millis() - t0 < sec * 1000) {
    float a[3], g[3]; if (!waitReady(0x03) || !readAG(a, g)) continue;
    float w = 0; for (int i = 0; i < 3; i++) { float gi = g[i] - b[i]; w += gi * gi; s[i] += a[i]; } n++;
    if (sqrtf(w) > 2.0f) return false;
  }
  for (int i = 0; i < 3; i++) g0[i] = s[i] / max(n, 1);
  return true;
}
float angleBetween(const float u[3], const float v[3]) {
  float d = (u[0] * v[0] + u[1] * v[1] + u[2] * v[2]) / (sqrtf(u[0] * u[0] + u[1] * u[1] + u[2] * u[2]) * sqrtf(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]));
  return acosf(constrain(d, -1.0f, 1.0f)) * RAD_TO_DEG;
}
void calGyro() {
  normalMode();
  const char* ax = "XYZ";
  Serial.println("GYRO CALIBRATION  (send q at any time to stop)");
  Serial.println("Step 1 of 2: put the board down flat and do not touch it (10 s)...");
  float zero[3] = {0, 0, 0}, tmp[3];
  uint32_t tw = millis();
  while (!stillWindow(zero, tmp, 1.0f)) { if (keyPressed()) return; if (millis() - tw > 60000) { Serial.println("  never still - stopped"); return; } }
  double s[3] = {0}, s2[3] = {0}; int n = 0; uint32_t t0 = millis();
  while (millis() - t0 < 10000) {
    float a[3], g[3]; if (!waitReady(0x03) || !readAG(a, g)) continue;
    for (int i = 0; i < 3; i++) { s[i] += g[i]; s2[i] += g[i] * g[i]; } n++;
  }
  float b[3], nz[3];
  for (int i = 0; i < 3; i++) { b[i] = s[i] / n; nz[i] = sqrt(max(0.0, s2[i] / n - b[i] * b[i])); }
  Serial.println("  bias  X " + f(b[0], 3) + "  Y " + f(b[1], 3) + "  Z " + f(b[2], 3) + " dps   (noise " + f(nz[0], 3) + " / " + f(nz[1], 3) + " / " + f(nz[2], 3) + " dps RMS, " + String(n) + " samples, " + f(tempC(), 1) + " degC)");
  result(fabsf(b[0]) < 10 && fabsf(b[1]) < 10 && fabsf(b[2]) < 10, "gyro bias within +-10 dps");

  Serial.println();
  Serial.println("Step 2 of 2: scale. Do 90-degree turns, each about a HORIZONTAL axis, holding still about 1 s before and after.");
  Serial.println("  X and Y: start flat (component side up) and tip the board onto one of its edges - try both its long and short edge.");
  Serial.println("  Z      : first stand the board on an edge and hold it, then roll it in its own plane onto a neighbouring edge.");
  Serial.println("  Each axis needs 2 good turns. Progress is shown after every turn.");
  float sum[3] = {0, 0, 0}; int cnt[3] = {0, 0, 0};
  uint32_t tStart = millis();
  while (cnt[0] < 2 || cnt[1] < 2 || cnt[2] < 2) {
    if (keyPressed()) { Serial.println("  stopped"); return; }
    if (millis() - tStart > 300000) { Serial.println("  5 minutes up - stopped"); break; }
    float g0[3];
    if (!stillWindow(b, g0, 0.8f)) continue;                 // still: this is the "before" pose
    // integrate ALL rotation from the end of the still window (slow starts count too); the turn is over when it has
    // moved (> 15 dps at some point) and been still again for 0.6 s
    float ang[3] = {0, 0, 0}; uint32_t tl = micros(); bool moving = false; uint32_t stillSince = 0;
    while (true) {
      if (Serial.available()) break;
      float a[3], g[3]; if (!waitReady(0x03) || !readAG(a, g)) continue;
      uint32_t now = micros(); float dt = (now - tl) * 1e-6f; tl = now;
      float w = 0; for (int i = 0; i < 3; i++) { float gi = g[i] - b[i]; w += gi * gi; ang[i] += gi * dt; }
      w = sqrtf(w);
      if (w > 15) moving = true;
      if (!moving) {          // still waiting: restart the integral while the board stays put
        if (w < 2) { for (int i = 0; i < 3; i++) if (fabsf(ang[i]) < 1.0f) ang[i] = 0; }
        continue;
      }
      if (w < 2) { if (!stillSince) stillSince = millis(); if (millis() - stillSince > 600) break; } else stillSince = 0;
    }
    if (!moving) continue;
    float g1[3]; stillWindow(b, g1, 0.5f);
    float tot = sqrtf(ang[0] * ang[0] + ang[1] * ang[1] + ang[2] * ang[2]);
    int k = 0; for (int i = 1; i < 3; i++) if (fabsf(ang[i]) > fabsf(ang[k])) k = i;
    float purity = fabsf(ang[k]) / max(tot, 1e-3f);
    float gk = fabsf(g0[k]) / max(sqrtf(g0[0] * g0[0] + g0[1] * g0[1] + g0[2] * g0[2]), 1e-3f);
    // gravity's turn ABOUT axis k: angle between the before/after gravity vectors projected onto the plane normal to k
    // (exact even if axis k was not quite horizontal)
    float p0[3], p1[3]; for (int i = 0; i < 3; i++) { p0[i] = g0[i]; p1[i] = g1[i]; } p0[k] = 0; p1[k] = 0;
    float accAng = angleBetween(p0, p1);
    String msg = "  turn about " + String(ax[k]) + ": gyro " + f(fabsf(ang[k]), 1) + " deg, gravity " + f(accAng, 1) + " deg";
    if (accAng < 45 || accAng > 135) { Serial.println(msg + "  -> ignored: turn about 90 deg"); continue; }
    if (purity < 0.92f) { Serial.println(msg + "  -> ignored: the turn mixed axes (" + f(100 * purity, 0) + " % on " + ax[k] + "), turn about one edge"); continue; }
    if (gk > 0.6f) { Serial.println(msg + "  -> ignored: " + String(ax[k]) + " was too close to vertical at the start" + (k == 2 ? " (for Z: stand the board on an edge first)" : "")); continue; }
    if (cnt[k] >= 2) { Serial.println(msg + "  -> " + ax[k] + " already done; turn about another axis"); continue; }
    float sc = accAng / fabsf(ang[k]);
    sum[k] += sc; cnt[k]++;
    Serial.println(msg + "  -> scale " + f(sc, 4) + "   [X " + String(cnt[0]) + "/2, Y " + String(cnt[1]) + "/2, Z " + String(cnt[2]) + "/2]");
  }
  Serial.println();
  float sc[3];
  for (int i = 0; i < 3; i++) {
    sc[i] = cnt[i] ? sum[i] / cnt[i] : 1.0f;
    if (cnt[i]) result(sc[i] > 0.95f && sc[i] < 1.05f, String("gyro scale ") + ax[i] + " = " + f(sc[i], 4) + " (" + cnt[i] + " turns; 0.95..1.05)");
    else Serial.println(String("  gyro scale ") + ax[i] + ": not measured");
  }
  Serial.println("Lines for config.h (the bias is re-measured at every start-up anyway; the scale is applied to the gyro):");
  Serial.println("const float GYRO_BIAS_DPS[3] = {" + f(b[0], 3) + "f, " + f(b[1], 3) + "f, " + f(b[2], 3) + "f};   // " + f(tempC(), 1) + " degC");
  Serial.println("const float GYRO_SCALE[3] = {" + f(sc[0], 4) + "f, " + f(sc[1], 4) + "f, " + f(sc[2], 4) + "f};");
}

void plotter() {
  Serial.println("Plotter stream (Tools > Serial Plotter). Any key stops.");
  normalMode();
  uint32_t last = 0;
  while (!keyPressed()) {
    float a[3], g[3];
    if (millis() - last < 20 || !readAG(a, g)) continue;
    last = millis();
    Serial.print("ax:"); Serial.print(a[0], 3); Serial.print(",ay:"); Serial.print(a[1], 3); Serial.print(",az:"); Serial.print(a[2], 3);
    Serial.print(",gx:"); Serial.print(g[0], 1); Serial.print(",gy:"); Serial.print(g[1], 1); Serial.print(",gz:"); Serial.println(g[2], 1);
  }
  Serial.println("stopped");
}

void help() {
  Serial.println();
  Serial.println("IMU test (Nano 33 IoT on-board LSM6DS3). Send one letter:");
  Serial.println("  a  automatic tests (ID, self-test, still check)   s  self-test   r  still check");
  Serial.println("  f  six-face accelerometer test   t  gyro vs accelerometer tilt test   p  plotter stream   ?  help");
  Serial.println("  c  GYRO CALIBRATION: bias (10 s still) + scale per axis (90-degree turns)");
}

void summary() {
  Serial.println(String("Result: ") + nPass + " passed, " + nFail + " failed" + (nFail ? "  <-- check the FAIL lines" : "  - IMU OK"));
  nPass = nFail = 0;
}

void setup() {
  Serial.begin(115200);
  uint32_t t0 = millis(); while (!Serial && millis() - t0 < 4000) {}
  Wire.begin(); Wire.setClock(100000);
  pinMode(LED_BUILTIN, OUTPUT);
  help();
  Serial.println();
  if (testId()) { testSelf(); testRest(); }
  summary();
}

void loop() {
  digitalWrite(LED_BUILTIN, (millis() / 500) % 2);
  if (!Serial.available()) return;
  char c = Serial.read();
  if (c == '\n' || c == '\r' || c == ' ') return;
  while (Serial.available()) Serial.read();
  Serial.println();
  switch (c) {
    case 'a': if (testId()) { testSelf(); testRest(); } summary(); break;
    case 's': if (testId()) testSelf(); summary(); break;
    case 'r': if (testId()) testRest(); summary(); break;
    case 'f': if (testId()) testFaces(); summary(); break;
    case 't': if (testId()) testTilt(); summary(); break;
    case 'p': plotter(); break;
    case 'c': if (testId()) calGyro(); summary(); break;
    default: help();
  }
}
