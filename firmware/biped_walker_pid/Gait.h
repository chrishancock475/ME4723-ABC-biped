// Gait.h - walk / stand gait clock, gait plan lookup and the gain-scheduled LQR balance controller.
// This is a line-by-line port of the controller in analysis/physics_tipover_sim.m (clockStep, gaitAt,
// lqrTable / the LQR block in simulate), which is how the start/stop behaviour was tested.
#pragma once
#include <Arduino.h>
#include "gait_tables.h"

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
// PID balance on the torso pitch: a port of the 'pidOn' controller in analysis/physics_tipover_sim.m.
//   v_hip  = Kp[0]*pitch + Ki[0]*I + Kd[0]*pitch rate        I = integral of pitch (anti-windup |Ki*I| <= PID_I_MAX)
//   v_knee = Kp[1]*pitch + Ki[1]*I + Kd[1]*pitch rate
// added to the plan of the STANCE leg (the leg the robot rolls on in this step, left in step 0) or, with
// legsFloor, of every leg on the floor (the swing leg's share fades out/in over 15% of its swing).
// Units: rad, rad*s, rad/s -> rad, in the simulation's joint coordinates th (team q = TH_CAD - th).
// No joint-state feedback and no gain schedule (that is the difference from the LQR firmware).

// swing-leg weight (0..1) and the swinging leg (0 left, 1 right, -1 none: double support); as swingWeight in the sim
static float swingWeight(float tau, int& leg) {
  int step = (int)floorf(tau / GAIT_TS); float tl = tau - step * GAIT_TS; float tss = GAIT_TS - GAIT_TDS;
  if (tau <= 0 || tl < GAIT_TDS) { leg = -1; return 0; }
  leg = (step % 2 == 0) ? 1 : 0;         // step 0: left stance -> right leg swings
  float u = (tl - GAIT_TDS) / tss, bl = 0.15f;
  if (u < bl) return mjf(u / bl);
  if (u > 1 - bl) return mjf((1 - u) / bl);
  return 1;
}

struct Balance {
  float kp[2], ki[2], kd[2];  // [hip, knee]
  float iMax = 10.0f * DEG_TO_RAD, outMax = 25.0f * DEG_TO_RAD;
  bool legsFloor = false;
  float I = 0;               // integral of pitch [rad s]
  float u[4];                // last command (rad)
  float plan[4], planD[4];
  float du[4];
  float v[2];                // [hip, knee] correction before the leg weights

  void setGains(const float p[2], const float i[2], const float d[2]) {
    for (int k = 0; k < 2; k++) { kp[k] = p[k]; ki[k] = i[k]; kd[k] = d[k]; }
  }
  void reset(const float th[4]) { I = 0; for (int j = 0; j < 4; j++) { u[j] = th[j]; du[j] = 0; } v[0] = v[1] = 0; }
  void resetIntegral() { I = 0; }

  // one control step. gain = 0..1 (fades the corrections in/out; 0 = play the plan only, no integration)
  void step(float tau, float dt, float pitch, float pitchRate, float gain) {
    planAt(tau, plan, planD);
    if (gain > 0) {
      I += dt * pitch;
      float kiMax = max(fabsf(ki[0]), fabsf(ki[1]));
      if (kiMax > 0) { float lim = iMax / kiMax; I = constrain(I, -lim, lim); }
    }
    for (int k = 0; k < 2; k++) v[k] = kp[k] * pitch + ki[k] * I + kd[k] * pitchRate;
    float tm = fmodf(tau, GAIT_TC); if (tm < 0) tm += GAIT_TC;
    float lw[2];
    if (legsFloor) {
      int sw; float w = swingWeight(tm, sw);
      lw[0] = sw == 0 ? 1 - w : 1; lw[1] = sw == 1 ? 1 - w : 1;
    } else {
      int ls = ((int)floorf(tm / GAIT_TS)) % 2;   // 0 = left stance, 1 = right stance
      lw[0] = ls == 0 ? 1 : 0; lw[1] = ls == 1 ? 1 : 0;
    }
    for (int L = 0; L < 2; L++) {
      for (int k = 0; k < 2; k++) {
        int j = 2 * L + k;
        du[j] = constrain(gain * lw[L] * v[k], -outMax, outMax);
        u[j] = plan[j] + du[j];
      }
    }
  }
  void observe(float, const float*) {}   // kept for the same loop as the LQR firmware; the PID needs no servo model
};
