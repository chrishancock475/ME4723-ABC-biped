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
  // the standing pose the clock starts in and goes back to on reset(): config.h START_RIGHT_FOOT_AHEAD
  // start_r (2026-12-04): 1 = right foot ahead. Read at switch-on (after the saved values load) and at r from LIMP / FALLEN.
  bool startRight = START_RIGHT_FOOT_AHEAD;
  float standStart() const { return STAND_PHASE0 + (startRight ? GAIT_TS : 0.0f); }
  float tau = STAND_PHASE0 + (START_RIGHT_FOOT_AHEAD ? GAIT_TS : 0.0f), s = 0, u = 0, tau0 = 0, Td = 1, target = 0;
  bool hasTarget = false;
  // spacing of the standing phases the stop may land on: GAIT_TS = either foot ahead (normal stop);
  // GAIT_TC = only the home pose (the default stand, start_r; see step()) - used by the PC's "home" command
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

  void reset() { mode = CLK_STAND; tau = standStart(); s = 0; hasTarget = false; stopPeriod = GAIT_TS; fin = false; }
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
            // home (stopPeriod GAIT_TC): land on the DEFAULT stand (start_r), which is a step further on when that is right foot ahead
            float b = stopPhase + ((stopPeriod > GAIT_TS + 1e-3f && startRight) ? GAIT_TS : 0.0f);
            target = b + ceilf((x - b) / stopPeriod) * stopPeriod; hasTarget = true;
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
  // standing in the home pose? Home = the default stand (start_r, 2026-12-05): tau = standStart() + k*GAIT_TC
  bool atHome() const {
    float d = fmodf(tau - standStart(), GAIT_TC); if (d < 0) d += GAIT_TC;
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
  float ccT = 0, ccRefMM = -2, ccMaxDeg = 6, ccOff = 0, ccS = 0; int ccLeg = -1;
  float ctT = 0, ctRefMM = -2, ctRef2MM = -17.3f, ctMaxDeg = 12, ctPhi = 0, ctD = 0, ctI = 0, ctSd = 0;   // chassis tilt as the balancer (ct_t, ct_ref, ct_ref2, ct_max); see step
  float ccDs = 0, ccRef2MM = -15, ccBoth = 0;      // the same on two feet (cc_ds, cc_ref2)   // contact-centring loop (cc_t, cc_ref, cc_max; cc_s = the contact now); see step
  float ldK = 0, ldTau = 0.3f, ldMaxDeg = 8, ldLp = 0, ldOut = 0;                  // rocking damper on two feet (ld_k, ld_tau, ld_max); see step
  float gateTarget = -1;     // >= 0: the gate goes slowly to this (set while a step is being finished); < 0: it follows the clock speed
  float phiGate = 0;         // 0..1, follows the clock speed (see step)
  float phiScale = 1.0f;     // chassis rotation of a GAIT_PHI_RUNTIME table times this (phi_scale; 0 = none)
  float phiRef = 1.0f;       // share of that rotation the balance takes as its pitch reference (phi_ref). On the robot the legs
                             // take the rotation and the chassis stays near level (2026-11-30), so 0 may be the truer value.
  float kScale = 1.0f, maxOut = LQR_MAX, wn = SERVO_WN, zeta = SERVO_ZETA;
  // SELF-MOTION PREDICTOR (2026-12-05; user: "use a predictive model to try and stop the shaking ... the notch filters alone
  // aren't working"). The one-leg shake is the balance loop itself: in every recorded shake (4.6 to 7.3 Hz, both legs, notch
  // at 28 or 5.45 Hz) the loop from the pitch rate through the filters and gains to the standing knee and back has gain 1.0
  // at phase 0 (analysis/shake_predictor/ctrl_resp.py). The way back is quick: the chassis turns by about 0.21 of the
  // standing knee's correction, about 14 ms after it is commanded (the reaction to the moving leg, not the slow rocking).
  // So the balance was correcting the motion its own correction had just made. The model here predicts that share,
  //   pitch_self = pred_c x (standing knee's correction, pred_ms ago),
  // and the main loop takes it and its rate out of the IMU pitch and rate BEFORE the filters; the balance then answers
  // only the motion it did not cause. A notch moves the shake to where its phase lets it live; this takes the loop gain
  // away at all frequencies as far as the model is right. Model runs (analysis/shake_predictor/robustness.py): stops the
  // shake for pred_c 0.08 to 0.30 with pred_ms 0 to 14; too LATE is the bad side (pred_ms 30 shakes). pred_c 0 = off.
  float prC = 0.2f, prMs = 10;  // pred_c [deg of pitch per deg of knee correction], pred_ms [ms]. On by default since 2026-12-05 19:06:
                                // right-leg hold, knee swing 2.7 deg per 0.5 s against 8 to 13 without it, no 7 Hz line (one hold)
  float prHist[16] = {0}, prA = 0, prPrev = 0, prPitch = 0, prRate = 0; uint8_t prI = 0;
  void selfMotion() {        // once per control tick, before the pitch and rate filters: sets prPitch [rad], prRate [rad/s]
    if (prC == 0) { prPitch = 0; prRate = 0; prPrev = 0; return; }
    float kk = constrain(prMs, 0.0f, 65.0f) * 0.001f * CTRL_HZ; int k0 = (int)kk; float fr = kk - k0;
    float p = prC * ((1 - fr) * prHist[(prI - 1 - k0) & 15] + fr * prHist[(prI - 2 - k0) & 15]);
    prRate = (p - prPrev) * CTRL_HZ; prPitch = p; prPrev = p;
  }
  uint32_t kSet = 0;          // gain table: 0 = LQR_K (main), 1 = LQR_K_B (backup, lqr_alt.h); param k_set

  void reset(const float th[4]) { for (int j = 0; j < 4; j++) { qO[j] = th[j]; qdO[j] = 0; u[j] = th[j]; du[j] = 0; } tbE = 0; tbTilt = 0;
    ccOff = 0; ccLeg = -1; ccBoth = 0; ldLp = 0; ldOut = 0; ctPhi = 0; ctI = 0; ctSd = 0;
    for (int k = 0; k < 16; k++) prHist[k] = 0; prA = 0; prPrev = 0; prPitch = 0; prRate = 0;
    phiGate = 0; gateTarget = -1; }   // 2026-12-02: the rotation gate must not survive a lock (after a run that fell in the finish move the next
                                      // unlock stood with both thighs 4.6 deg back and fell forward, 2026-12-01 22:45)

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
    // CONTACT-CENTRING LOOP AND ROCKING DAMPER (2026-12-02; user: "implement a control loop to ensure the robot stays balanced
    // despite inaccuracies in the model"). On these soles (R 200 about the hip, weight below the hip) the robot is a rocker and
    // rights itself in pitch; what fails is the CONTACT of the standing foot leaving its tab (-22.9..+18.7 mm), which has no
    // sideways support outside it. Six hands-off lifts of 2026-12-02 sorted by that contact alone. So:
    //  (1) cc: while one foot carries the robot, the standing foot's contact s = -200 mm x (hip q + knee q - pitch), from the
    //      measured pitch and the servo observer, is brought to cc_ref by a slow turn of the STANDING HIP (integral, time
    //      constant cc_t; +1 deg of hip q moves the contact about -3.5 mm at once and -1.9 mm once the pitch has answered).
    //      It needs no mass model: whatever pitch the robot hangs at, the contact is put back under the tab's middle.
    //  (2) ld: while both feet are down, both hips take a share ld_k of the pitch SWING (pitch minus its own slow mean, time
    //      constant ld_tau) the way that keeps the chassis upright over the rocking legs: thighs back as it rocks forward.
    //      The hips' own part is taken out of the measured pitch first (the IMU is on the chassis), otherwise this feeds
    //      itself. After a touch-down the robot came down 5 deg back and rocked over forward in 1 s (three runs).
    // Both are off at 0 (cc_t, ld_k), limited (cc_max, ld_max) and return to 0 when their condition ends.
    {
      const float dt = 1.0f / CTRL_HZ;
      float ph = fmodf(tau, GAIT_TC); if (ph < 0) ph += GAIT_TC;
      int st = ph < GAIT_TS ? 0 : 2;                                  // the leg that stands in this step: left, then right
      bool single = fmodf(tau, GAIT_TS) >= GAIT_TDS;
      ccS = -200.0f * ((TH_CAD[st] - qO[st]) + (TH_CAD[st + 1] - qO[st + 1]) - pitch);      // [mm], + = toward the toe
      // CHASSIS TILT AS THE BALANCER (ct; user 2026-12-02: "use the tilt of the chassis as a balancer ... take into account
      // the tilt when you get to the desired position. I want you to make this a feature of the gait"). The chassis is turned
      // on both hips while the legs keep their angles to the floor, and the balance is told to expect that tilt (its pitch
      // reference moves with it), exactly as the gait's own rotation (phi) is applied. Turning the chassis does not move the
      // contact by itself: the contact is worked out from hip + knee - pitch, and both change together, so this loop does
      // not see its own motion (the fault of cc on two feet). What it does: the torso's weight hangs about 26 mm below the hip
      // axis, so the top tilted BACK swings weight forward, about 0.24 mm of the whole robot's weight per degree, and the
      // rocker then rolls until that weight is over the contact: about 0.8 mm of contact per degree, slowly (the rocking
      // period is 1.4 s). So the tilt is an integral of the contact error with a time constant ct_t of that order or longer.
      // Targets: ct_ref on one foot, ct_ref2 for the front foot while both are down. Limit ct_max. 0 = off.
      {
        float tl = ctMaxDeg * DEG_TO_RAD;
        // ct_d: the rocking itself has almost no damping (0.94 per half swing measured), and an integral alone pushing on it
        // makes it swing (sim batch ct1: the mean contact right, the swing three times as wide, the fast setting fell; an
        // integral is only stable there with ct_t above about 6 s). So the tilt also follows the contact's SPEED: as the
        // robot rolls forward (contact moving toe-ward) the top tilts forward, which is the way that slows a rocker.
        // ct_d [deg per mm/s], on the speed low-passed over 0.1 s.
        float sd = -200.0f * (-(qdO[st]) - qdO[st + 1] - pitchRate);     // d(ccS)/dt [mm/s]: q = TH_CAD - th
        ctSd += dt * (sd - ctSd) / 0.1f;
        if (ctT > 0 && gain >= 1.0f) ctI = constrain(ctI + dt * (ccS - (single ? ctRefMM : ctRef2MM)) * 0.45f * DEG_TO_RAD / ctT, -tl, tl);
        else ctI -= constrain(ctI, -dt * 0.1f, dt * 0.1f);            // back to level at 6 deg/s
        float want = constrain(ctI + ((ctT > 0 && gain >= 1.0f) ? ctD * DEG_TO_RAD * ctSd : 0.0f), -tl, tl);
        ctPhi += constrain(want - ctPhi, -dt * 1.0f, dt * 1.0f);      // 57 deg/s at most
        plan[0] -= ctPhi; plan[2] -= ctPhi; x[0] -= ctPhi;            // + = top forward, as phi
      }
      float clim = ccMaxDeg * DEG_TO_RAD;
      // On two feet too (cc_ds 1, 2026-12-02 21:11: an unlock from +3.3 deg crept forward while the balance turned the thighs
      // and shins BACK, which ran both feet's contacts to their toe ends, +68 mm in 0.8 s, and the robot went over the toes):
      // there BOTH hips turn together, so that the feet keep their spacing, until the FRONT foot's contact is at cc_ref2.
      bool ds = !single && ccDs > 0.5f;
      // Not while a step is being FINISHED (the foot coming down after a stop, gateTarget >= 0): the turn then goes back to 0
      // at 11 deg/s, about half a second, so that the standing foot is where the plan has it when the other foot lands.
      if (ccT > 0 && gain > 0 && ((single && gateTarget < 0) || ds)) {
        if (ccLeg != st) { ccLeg = st; if (ccBoth < 0.5f) ccOff = 0; }
        ccOff = constrain(ccOff + dt * (ccS - (single ? ccRefMM : ccRef2MM)) * 0.4f * DEG_TO_RAD / ccT, -clim, clim);
      } else ccOff -= constrain(ccOff, -dt * 0.2f, dt * 0.2f);        // back to 0 at 11 deg/s
      // BOTH hips also on one foot (2026-12-03 00:36: with the standing hip alone turned 6 deg forward the lifted foot came down
      // about 20 mm closer to the standing foot than planned and its tab hit the standing foot's tab; user: 'it collided with
      // the other foot tab'). The lifted leg now turns with the standing one, so the feet keep the plan's spacing.
      // (Turning the lifted leg's hip as well was tried in the sim, batch cc2: the legs were through each other 65 % of the
      // one-foot time against 9 % without the loop. Not used.)
      ccBoth += constrain((ds ? 1.0f : 0.0f) - ccBoth, -dt * 3.0f, dt * 3.0f);       // the other hip's share on two feet: in or out in 0.33 s
      if (ccLeg >= 0) { plan[ccLeg] -= ccOff; plan[2 - ccLeg] -= ccOff * ccBoth; }   // th = TH_CAD - q
      float in = x[0] - ldOut;                                        // the legs' part of the pitch
      ldLp += dt * (in - ldLp) / max(ldTau, dt);
      float llim = ldMaxDeg * DEG_TO_RAD, want = (ldK > 0 && gain > 0 && !single) ? constrain(ldK * (in - ldLp), -llim, llim) : 0.0f;
      float stp = constrain(want - ldOut, -dt * 1.5f, dt * 1.5f);     // 86 deg/s
      ldOut += stp; plan[0] += ldOut; plan[2] += ldOut; planD[0] += stp / dt; planD[2] += stp / dt;
    }
    for (int j = 0; j < 4; j++) { x[2 + j] = qO[j] - plan[j]; x[6 + j] = qdO[j] - planD[j]; }
    int ik =(int)(tau * LQR_N / GAIT_TC + 0.5f); if (ik >= LQR_N) ik = LQR_N - 1; if (ik < 0) ik = 0;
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
    {   // the predictor's record: the standing knee's correction, only while one foot carries the robot (in and out in 0.2 s)
      float ph = fmodf(tau, GAIT_TC); if (ph < 0) ph += GAIT_TC;
      bool single = fmodf(tau, GAIT_TS) >= GAIT_TDS;
      prA += constrain(((single && gain > 0) ? 1.0f : 0.0f) - prA, -5.0f / CTRL_HZ, 5.0f / CTRL_HZ);
      prHist[prI & 15] = prA * du[(ph < GAIT_TS ? 0 : 2) + 1]; prI++;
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
