// Blackbox.h - flight recorder: the last 2.56 s of the control loop at 100 Hz, kept in RAM (spec SPEC-FBW-001, tool R1).
// Bluetooth telemetry is 10 Hz and about 0.4 s late, and carries no balance corrections; a fall takes 0.7 s. The
// recorder keeps what the controller saw and sent, and the PC fetches it afterwards (pc_controller/tests/bb_fetch.py).
//
// Recording
//   - starts (cleared) when the robot starts balancing: u (unlock) or b from the rest pose;
//   - stops by itself 0.5 s after the robot leaves the balancing state (a fall, x, or h);
//   - bb arm starts it by hand (for a pose held with the balance off) and bb stop ends it.
//   A lock while the robot keeps balancing (keep-alive lost) does NOT stop it: a later fall must still be caught.
//   The next u clears it, so fetch the recording before unlocking again.
// Commands (biped_walker.ino)
//   bb                      status line: bb <samples> <mode 0 stopped | 1 auto | 2 by hand> <robot ms now> <ms of the newest sample>
//   bb arm | bb stop
//   bb get [from [n [gap]]] robot LOCKED only. Sends samples from..from+n-1 (all by default), one line each, then
//                           "bbend <end sample>". gap = ms between Bluetooth packets for this download (20-200, default 70).
// One sample line = '#' + 38 base64 characters (28 bytes, no padding): with the line end exactly two 20-byte packets.
// The 28 bytes, little endian:
//   u16 flags   bits 0-9 sample number (0 = oldest), 10-12 robot state (0 HOLD 1 RUN 2 FALLEN 3 LIMP 4 CAL),
//               13-14 gait clock (0 stand 1 start 2 walk 3 stop), 15 locked
//   u16 ms      robot millis(), low 16 bits
//   i16 pitch [0.01 deg], i16 pitch rate [0.1 deg/s], i16 roll [0.01 deg]   (IMU values the fall detection uses)
//   i16 q[4]    commanded joint angles as sent to the servos, team convention [0.01 deg]
//   i16 du[4]   balance corrections inside q, same convention [0.01 deg] (0 when not balancing)
//   u8 gain     balance fade 0..200 = 0..100 %  (k_scale is not in it: read it with pget)
//   u8 phase    gait time tau / GAIT_TC * 256
#pragma once
#include <Arduino.h>

#ifndef BB_N
#define BB_N 256                   // samples. 28 B each = 7.2 KB of the 32 KB RAM; the Bluetooth update needs 4.7 KB of stack
#endif

struct BbSample {
  uint16_t flags, ms;
  int16_t pitch, rate, roll, q[4], du[4];
  uint8_t gain, phase;
};
static_assert(sizeof(BbSample) == 28, "BbSample must be 28 bytes (bb_fetch.py)");

static inline int16_t bbI16(float v) { return (int16_t)lroundf(constrain(v, -32767.0f, 32767.0f)); }

struct Blackbox {
  enum : uint8_t { BB_STOPPED = 0, BB_AUTO = 1, BB_HAND = 2 };   // (MANUAL and AUTOMATIC are macros of the carrier library)
  static const uint8_t TAIL_N = 50;   // samples recorded after the robot stops balancing (0.5 s)
  BbSample buf[BB_N];
  volatile uint16_t head = 0, count = 0;   // head = next sample to write
  volatile uint8_t mode = BB_STOPPED;
  uint8_t tail = 0, tick = 0;
  uint32_t lastMs = 0;                     // millis() of the newest sample, all 32 bits

  void arm(uint8_t m) { mode = BB_STOPPED; head = 0; count = 0; tail = TAIL_N; tick = 0; mode = m; }
  void stop() { mode = BB_STOPPED; }

  // call every control tick (every = ticks per sample); true when a sample is due. running = balancing or walking.
  bool due(bool running, uint8_t every) {
    if (mode == BB_STOPPED || ++tick < every) return false;
    tick = 0;
    if (mode == BB_AUTO) {
      if (running) tail = TAIL_N;
      else if (!tail) { mode = BB_STOPPED; return false; }
      else tail--;
    }
    return true;
  }
  BbSample& next() {
    BbSample& s = buf[head];
    head = head + 1 >= BB_N ? 0 : head + 1;
    if (count < BB_N) count++;
    return s;
  }
  // sample i of the recording (0 = oldest) as a text line; out needs 40 characters. Only while stopped.
  void line(uint16_t i, char* out) const {
    uint16_t k = (count < BB_N ? 0 : head) + i; if (k >= BB_N) k -= BB_N;
    BbSample s = buf[k]; s.flags = (uint16_t)((s.flags & 0xFC00u) | (i & 0x3FFu));
    static const char A[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    const uint8_t* b = (const uint8_t*)&s; const int n = sizeof(BbSample);
    char* p = out; *p++ = '#';
    for (int j = 0; j < n; j += 3) {
      uint32_t v = (uint32_t)b[j] << 16;
      if (j + 1 < n) v |= (uint32_t)b[j + 1] << 8;
      if (j + 2 < n) v |= b[j + 2];
      *p++ = A[v >> 18]; *p++ = A[(v >> 12) & 63];
      if (j + 1 < n) *p++ = A[(v >> 6) & 63];
      if (j + 2 < n) *p++ = A[v & 63];
    }
    *p = 0;
  }
};
