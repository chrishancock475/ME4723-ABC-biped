// RateFilter.h - filters on the gyro pitch rate before the balance controller uses it (2026-11-27).
// Why: the servos and legs have a lightly damped mode near 27-30 Hz. The LQR's rate feedback passed it straight into
// the joint commands: on 2026-11-26 the recorder showed the left knee commanded +-16 deg at 30 Hz while the robot
// "stood" at k_scale 0.5 (analysis/results_physics/asbuilt_100mm_legs.md, sections 11-12). A notch at that frequency
// and a 2nd-order low-pass keep the band out of the commands; the lag they add at the 1 Hz balance motion is about 11 deg.
// Run-time parameters (Params): rate_lp [Hz, 0 = off], notch_f [Hz, 0 = off], notch_q.
#pragma once
#include <Arduino.h>

// sin and cos by series, good to 0.1 % up to 1.9 rad (60 Hz at the 200 Hz loop): sinf / cosf cost 5 KB of program
// space, and the Bluetooth update only has about 7 KB to spare
static inline float rfSin(float w) { float w2 = w * w; return w * (1 - w2 / 6 * (1 - w2 / 20 * (1 - w2 / 42 * (1 - w2 / 72)))); }
static inline float rfCos(float w) { float w2 = w * w; return 1 - w2 / 2 * (1 - w2 / 12 * (1 - w2 / 30 * (1 - w2 / 56))); }

struct Biquad {              // direct form II transposed; pass-through until lowpass() / notch() is called
  float b0 = 1, b1 = 0, b2 = 0, a1 = 0, a2 = 0, z1 = 0, z2 = 0;
  void off() { b0 = 1; b1 = b2 = a1 = a2 = 0; }
  void lowpass(float fc, float fs) {            // 2nd-order Butterworth
    if (fc <= 0 || fc > 0.3f * fs) { off(); return; }
    float w = 6.2831853f * fc / fs, c = rfCos(w), al = rfSin(w) / 1.41421356f, a0 = 1 + al;
    b0 = (1 - c) / 2 / a0; b1 = (1 - c) / a0; b2 = b0; a1 = -2 * c / a0; a2 = (1 - al) / a0;
  }
  void notch(float f0, float q, float fs) {
    if (f0 <= 0 || f0 > 0.3f * fs || q <= 0) { off(); return; }
    float w = 6.2831853f * f0 / fs, c = rfCos(w), al = rfSin(w) / (2 * q), a0 = 1 + al;
    b0 = 1 / a0; b1 = -2 * c / a0; b2 = b0; a1 = b1; a2 = (1 - al) / a0;
  }
  inline float step(float x) {
    float y = b0 * x + z1;
    z1 = b1 * x - a1 * y + z2;
    z2 = b2 * x - a2 * y;
    return y;
  }
};
