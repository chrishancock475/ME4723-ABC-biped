// Gait.h - walk / stand gait clock, gait plan lookup and the gain-scheduled LQR balance controller.
// This is a line-by-line port of the controller in analysis/physics_tipover_sim.m (clockStep, gaitAt,
// lqrTable / the LQR block in simulate), which is how the start/stop behaviour was tested.
#pragma once
#include <Arduino.h>
#include "tables.h"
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
  // where in the step a stop lands [gait s from the start of the step]. STAND_PHASE0 = the standing pose (normal). Set to
  // the touch-down phase (parameter stop_ph) the robot stops AS THE LIFTED FOOT TOUCHES and balances there, instead of
  // going on through the loading (user, 2026-11-30: "shift it to balancing mode after touchdown").
  float stopPhase = STAND_PHASE0;
  // FINISH THE STEP (2026-11-30): from a stop that landed inside a step (stopPhase), travel to the next standing pose in one
  // minimum-jerk move of Tf seconds, as its own ramp (no start ramp, no dependence on when a stop request arrives). It
  // runs as CLK_STOP with fin set. Returns false when the clock is not standing or is already at a standing pose.
  bool fin = false;
  bool finish(float Tf) {
    if (mode != CLK_STAND || atStandPose()) return false;
    target = STAND_PHASE0 + ceilf((tau - STAND_PHASE0) / GAIT_TS) * GAIT_TS;
    mode = CLK_STOP; fin = true; u = 0; tau0 = tau; Td = max(0.2f, Tf); hasTarget = false; return true;
  }
  bool atStandPose() const { float d = fmodf(tau - STAND_PHASE0, GAIT_TS); if (d < 0) d += GAIT_TS; return d < 1e-3f || d > GAIT_TS - 1e-3f; }

  void reset() { mode = CLK_STAND; tau = STAND_PHASE0; s = 0; hasTarget = false; stopPeriod = GAIT_TS; fin = false; }
  // as reset, but to the standing pose NEAREST in gait time: after a step that has put the right foot ahead that is the
  // mirrored pose (STAND_PHASE0 + GAIT_TS), not the home pose. (2026-11-30: the hold after a step put the legs back to the
  // home pose at once and undid the step; user: "shift it to the reverse where the right foot is forward".)
  void resetNearest() {
    float k = roundf((tau - STAND_PHASE0) / GAIT_TS); float t = STAND_PHASE0 + k * GAIT_TS;
    while (t >= GAIT_TC) t -= GAIT_TC; while (t < 0) t += GAIT_TC;
    mode = CLK_STAND; tau = t; s = 0; hasTarget = false; stopPeriod = GAIT_TS; fin = false;
  }
  bool mirrored() const { float d = fmodf(tau - STAND_PHASE0 + 0.5f * GAIT_TS, GAIT_TC); if (d < 0) d += GAIT_TC; return d >= GAIT_TS; }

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
            target = stopPhase + ceilf((x - stopPhase) / stopPeriod) * stopPeriod; hasTarget = true;
          }
          if (tau >= target - DECEL_D) { mode = CLK_STOP; u = 0; tau0 = tau; Td = 2 * (target - tau); }
        }
        break;
      case CLK_STOP:
        u = min(1.0f, u + dt / Td);
        if (fin) { tau = tau0 + (target - tau0) * mjf(u); s = (target - tau0) * 30.0f * u * u * (1 - u) * (1 - u) / Td; }
        else { s = 1 - mjf(u); tau = tau0 + Td * (u - mji(u)); }
        if (u >= 1) { mode = CLK_STAND; tau = target; s = 0; hasTarget = false; fin = false; }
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

#ifdef GAIT_PHI_N
// planned chassis pitch and its gait-time rate at tau (tables with a planned tilt only: gait option tilt / tiltDown)
static void phiAt(float tau, float& ph, float& phd) {
  const float h = GAIT_TC / GAIT_PHI_N;
  float x = tau / h; int i = (int)floorf(x); float f = x - i;
  i %= GAIT_PHI_N; if (i < 0) i += GAIT_PHI_N;
  float y0 = GAIT_PHI[i], y1 = GAIT_PHI[(i + 1) % GAIT_PHI_N];
  ph = y0 + f * (y1 - y0); phd = (y1 - y0) / h;
}
#endif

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
  float kKnee = 1.0f;        // the two KNEES' corrections times this (k_knee) while ONE foot carries the robot (from the lift to the
                             // end of the loading); on two feet in the rock they are full. The hips keep k_scale alone.
  float phiOutS = 1.5f;      // seconds the whole rotation takes to leave once the gait has stopped (phi_out)
  float tbKp = 0, tbKd = 0, tbMaxDeg = 4, tbRateDps = 20, tbTau = 0.1f;   // tilt balance loop (tb_kp, tb_kd, tb_max, tb_rate); see step
  float tbE = 0, tbTilt = 0;
  float gateTarget = -1;     // >= 0: the gate goes slowly to this (set while a step is being finished); < 0: it follows the clock speed
  float phiGate = 0;         // 0..1, follows the clock speed (see step)
  float phiScale = 1.0f;     // chassis rotation of a GAIT_PHI_RUNTIME table times this (phi_scale; 0 = none)
  float phiRef = 1.0f;       // share of that rotation the balance takes as its pitch reference (phi_ref). On the robot the legs
                             // take the rotation and the chassis stays near level (2026-11-30), so 0 may be the truer value.
  float kScale = 1.0f, maxOut = LQR_MAX, wn = SERVO_WN, zeta = SERVO_ZETA;
  uint32_t kSet = 0;          // gain table: 0 = LQR_K (main), 1 = LQR_K_B (backup, lqr_alt.h); param k_set

  void reset(const float th[4]) { for (int j = 0; j < 4; j++) { qO[j] = th[j]; qdO[j] = 0; u[j] = th[j]; du[j] = 0; } tbE = 0; tbTilt = 0; }

  // one control step. gain = 0..1 (fades the balance corrections in/out; 0 = play the plan only)
  void step(float tau, float s, float pitch, float pitchRate, float gain) {
    planAt(tau, plan, planD);
    for (int j = 0; j < 4; j++) planD[j] *= s;
    float x[10] = {pitch, pitchRate};
#ifdef GAIT_PHI_N
    {
      float ph, phd; phiAt(tau, ph, phd);
#ifdef GAIT_PHI_RUNTIME
      // the rotation is applied HERE to a plan made with the chassis level: both hips turn by it (th = level - phi). It is
      // multiplied by the clock speed, so standing (s = 0) is level and a stop takes it out with the gait.
      // The gate follows the clock speed quickly upward and SLOWLY downward (1.5 s for all of it): on 2026-11-30 19:25 a stop
      // took the whole 18 deg out in 0.6 s, as fast as the gait stopped, and that threw the robot forward after its first landing.
      { const float dt = 1.0f / CTRL_HZ;
        if (gateTarget >= 0) phiGate += constrain(gateTarget - phiGate, -dt / phiOutS, dt / phiOutS);   // finishing a step: slowly toward phi_fin, never the fast rise
        else phiGate += constrain(s - phiGate, -dt / phiOutS, dt / 0.3f); }
      float g = phiScale * phiGate; ph *= g; phd *= g * s;
      plan[0] -= ph; plan[2] -= ph; planD[0] -= phd; planD[2] -= phd;
      x[0] -= phiRef * ph; x[1] -= phiRef * phd;
#else
      x[0] -= ph; x[1] -= s * phd;   // rotation baked into the table: the pitch error is measured from the planned tilt
#endif
    }
#endif
    // TILT BALANCE LOOP (2026-12-01, docs/SPEC_tilt_balance_controller.md; user: "use the chassis tilt for fine balance
    // adjustments"): small slow turns of both hips together from the pitch error the balance sees. A forward error turns both
    // thighs forward under the chassis. Low-passed, limited and slewed so that it stays far below the 5 Hz at which the
    // standing knee has swung. Off while the balance is off (it then returns to 0 at the slew rate). tb_kp 0 = off.
    {
      const float dt = 1.0f / CTRL_HZ;
      tbE += dt * (x[0] - tbE) / max(tbTau, dt);
      float want = (gain > 0 && tbKp > 0) ? -(tbKp * tbE + tbKd * x[1]) : 0.0f;
      float lim = tbMaxDeg * DEG_TO_RAD, st = tbRateDps * DEG_TO_RAD * dt;
      want = constrain(want, -lim, lim);
      float stp = constrain(want - tbTilt, -st, st);
      tbTilt += stp; plan[0] += tbTilt; plan[2] += tbTilt; planD[0] += stp / dt; planD[2] += stp / dt;
    }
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
      if ((j == 1 || j == 3) && fmodf(tau, GAIT_TS) >= GAIT_TDS) a *= kKnee;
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
