// Gait.h - walk / stand gait clock, gait plan lookup and the gain-scheduled LQR balance controller.
// This is a line-by-line port of the controller in analysis/physics_tipover_sim.m (clockStep, gaitAt,
// lqrTable / the LQR block in simulate), which is how the start/stop behaviour was tested.
#pragma once
#include <Arduino.h>
#include "gait_tables.h"
#ifndef USE_LQR_BACKUP
#define USE_LQR_BACKUP 1
#endif
#if USE_LQR_BACKUP
#include "lqr_alt.h"
#endif

static inline float mjf(float x) { return x * x * x * (10.0f + x * (-15.0f + 6.0f * x)); }      // min-jerk 0..1
static inline float mji(float x) { float x4 = x * x * x * x; return x4 * (2.5f + x * (-3.0f + x)); }  // its integral

// ------------------------------------------------------------------------------------- gait clock
// tau = gait time (0..GAIT_TC), s = gait speed (gait seconds per second; 1 = the planned 1.6 s/step).
//  STAND: s = 0, tau parked at STAND_PHASE0 + k*GAIT_TS = the start of a double support (both feet down,
//         legs straight; the moment a foot lands). Standing at MID double support was tried in the
//         simulation and the walk that follows falls, so don't move it there.
//  START: s ramps 0 -> 1 (minimum jerk) over RAMP_T seconds.
//  WALK : s = 1. When walking is no longer requested, pick the first standing phase at least DECEL_D
//         of gait time ahead, keep walking until DECEL_D before it, then
//  STOP : s ramps 1 -> 0 so tau lands exactly on that standing phase.
// A request that changes during START or STOP is acted on when that ramp has finished.
enum ClockMode : uint8_t { CLK_STAND = 0, CLK_START = 1, CLK_WALK = 2, CLK_STOP = 3 };

struct GaitClock {
  ClockMode mode = CLK_STAND;
  float tau = STAND_PHASE0, s = 0, u = 0, tau0 = 0, Td = 1, target = 0;
  bool hasTarget = false;
  // spacing of the standing phases the stop may land on: GAIT_TS = either foot ahead (normal stop);
  // GAIT_TC = only the home pose (STAND_PHASE0, left foot ahead) - used by the PC's "home" command
  float stopPeriod = GAIT_TS;

  void reset() { mode = CLK_STAND; tau = STAND_PHASE0; s = 0; hasTarget = false; stopPeriod = GAIT_TS; }

  void step(float dt, bool walk) {
    switch (mode) {
      case CLK_STAND:
        s = 0;
        if (walk) { mode = CLK_START; u = 0; tau0 = tau; }
        break;
      case CLK_START:
        u = min(1.0f, u + dt / RAMP_T);
        s = mjf(u); tau = tau0 + RAMP_T * mji(u);
        if (u >= 1) mode = CLK_WALK;
        break;
      case CLK_WALK:
        s = 1; tau += dt;
        if (walk) { hasTarget = false; }
        else {
          if (!hasTarget) {
            float x = tau + DECEL_D;
            target = STAND_PHASE0 + ceilf((x - STAND_PHASE0) / stopPeriod) * stopPeriod; hasTarget = true;
          }
          if (tau >= target - DECEL_D) { mode = CLK_STOP; u = 0; tau0 = tau; Td = 2 * (target - tau); }
        }
        break;
      case CLK_STOP:
        u = min(1.0f, u + dt / Td);
        s = 1 - mjf(u); tau = tau0 + Td * (u - mji(u));
        if (u >= 1) { mode = CLK_STAND; tau = target; s = 0; hasTarget = false; }
        break;
    }
    if (tau >= GAIT_TC) { tau -= GAIT_TC; tau0 -= GAIT_TC; target -= GAIT_TC; }
  }
  bool moving() const { return mode != CLK_STAND; }
  // standing in the home pose (tau = STAND_PHASE0 + k*GAIT_TC)?
  bool atHome() const {
    float d = fmodf(tau - STAND_PHASE0, GAIT_TC); if (d < 0) d += GAIT_TC;
    return mode == CLK_STAND && (d < 1e-3f || d > GAIT_TC - 1e-3f);
  }
};

// ------------------------------------------------------------------------------------- gait plan
// th, thd (per gait second) at gait time tau: cubic Hermite through the table samples and slopes
static void planAt(float tau, float th[4], float thd[4]) {
  const float h = GAIT_TC / GAIT_N;
  float x = tau / h; int i = (int)floorf(x); float f = x - i;
  i %= GAIT_N; if (i < 0) i += GAIT_N;
  int i1 = (i + 1) % GAIT_N;
  float f2 = f * f, f3 = f2 * f;
  float h00 = 2 * f3 - 3 * f2 + 1, h10 = f3 - 2 * f2 + f, h01 = -2 * f3 + 3 * f2, h11 = f3 - f2;
  float d00 = (6 * f2 - 6 * f) / h, d10 = 3 * f2 - 4 * f + 1, d01 = (-6 * f2 + 6 * f) / h, d11 = 3 * f2 - 2 * f;
  for (int j = 0; j < 4; j++) {
    float y0 = GAIT_TH[i][j], y1 = GAIT_TH[i1][j], m0 = GAIT_THD[i][j], m1 = GAIT_THD[i1][j];
    th[j] = h00 * y0 + h10 * h * m0 + h01 * y1 + h11 * h * m1;
    thd[j] = d00 * y0 + d10 * m0 + d01 * y1 + d11 * m1;
  }
}

// ------------------------------------------------------------------------------------- controller
// State x = {pitch, pitch rate, th - plan (4), thd - plan (4)}; th/thd come from a 2nd-order model of the
// servos fed with the commands actually sent (the servos have no position feedback).
// u = plan - K(tau) x, limited to +-LQR_MAX per joint.
struct Balance {
  float qO[4], qdO[4];       // servo observer (simulation joint coordinates, rad)
  float u[4];                // last command (rad)
  float plan[4], planD[4];   // plan at the current tau (rad, rad/s)
  float du[4];
  // tunable at run time (Params.h): overall gain on K, correction limit, servo observer model
  float kScale = 1.0f, maxOut = LQR_MAX, wn = SERVO_WN, zeta = SERVO_ZETA;
  uint32_t kSet = 0;          // gain table: 0 = LQR_K (main), 1 = LQR_K_B (backup, lqr_alt.h); param k_set

  void reset(const float th[4]) { for (int j = 0; j < 4; j++) { qO[j] = th[j]; qdO[j] = 0; u[j] = th[j]; du[j] = 0; } }

  // one control step. gain = 0..1 (fades the balance corrections in/out; 0 = play the plan only)
  void step(float tau, float s, float pitch, float pitchRate, float gain) {
    planAt(tau, plan, planD);
    for (int j = 0; j < 4; j++) planD[j] *= s;
    float x[10] = {pitch, pitchRate};
    for (int j = 0; j < 4; j++) { x[2 + j] = qO[j] - plan[j]; x[6 + j] = qdO[j] - planD[j]; }
    int ik = (int)(tau * LQR_N / GAIT_TC + 0.5f); if (ik >= LQR_N) ik = LQR_N - 1; if (ik < 0) ik = 0;
    for (int j = 0; j < 4; j++) {
      float a = 0;
#if USE_LQR_BACKUP
      const float (*Kt)[4][10] = kSet == 1 ? LQR_K_B : LQR_K;
#else
      const float (*Kt)[4][10] = LQR_K;      // backup table left out of this build (config.h USE_LQR_BACKUP 0)
#endif
      for (int k = 0; k < 10; k++) a += Kt[ik][j][k] * x[k];
      a = -a * gain * kScale;
      du[j] = constrain(a, -maxOut, maxOut);
      u[j] = plan[j] + du[j];
    }
  }
  // advance the servo observer with what was actually sent (rad, simulation coordinates)
  void observe(float dt, const float sent[4]) {
    for (int j = 0; j < 4; j++) {
      float qdd = wn * wn * (sent[j] - qO[j]) - 2 * zeta * wn * qdO[j];
      qdO[j] += dt * qdd; qO[j] += dt * qdO[j];
    }
  }
};
