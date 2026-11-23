// Ota.h - firmware update over Bluetooth (the USB port is not reachable on the assembled robot).
// The same file is in biped_walker and biped_walker_pid. PC side: pc_controller, Tuning window > Update firmware.
//
// How it works:
//   1. The PC compresses the new sketch (.bin from arduino-cli / Arduino IDE "Export compiled binary") with a small
//      LZSS code (12-bit offset, 4-bit length, see decode() below / pc_controller/+biped/lzssPack.m).
//   2. "ota begin <csize> <rawsize> <ccrc> <rawcrc>" (hex). The robot must be LOCKED and still.
//      The compressed image goes to the TOP of the flash, below the saved constants (Params.h, last 2 rows), so it
//      never touches the running program. The new program must also end below it (checked here).
//   3. The PC writes the compressed bytes to the data characteristic (Remote.h), each write = 4-byte offset + data,
//      with response (so the robot has stored each piece before the next one comes).
//   4. "ota end": the robot checks the CRC of what it stored, then unpacks it in a dry run and checks the size, the
//      CRC of the unpacked program and its vector table. Nothing is changed yet; a bad transfer is simply refused.
//   5. "ota apply": servos limp, then a routine that runs from RAM unpacks the image over the program, writes the first
//      row (vector table) LAST, checks the CRC of the written program (up to 3 tries) and restarts the Nano.
//      The 8 KB bootloader at 0x0000 is never touched: if power fails while writing, the first row is still erased, so
//      the board stays in the bootloader and a USB upload (double-tap reset) recovers it.
//   "ver" prints the running program's name, size, CRC and build time: the PC compares them with the file it sent.
//   "ota" prints the update state; "ota abort" cancels. No data for 30 s also cancels.
#pragma once
#include <Arduino.h>

// provided by the sketch
void reply(bool ok, const String& cmd, const String& why);
void say(const String& s);
bool otaSafe();                 // an update may start / be applied (robot locked and not moving)
void otaBeforeApply();          // let the last reply go out, servos limp
extern const char* FW_NAME;
extern const char* FW_BUILD;
extern "C" { extern uint32_t __etext; extern uint32_t __data_start__; extern uint32_t __data_end__; }

// code that must run from RAM (it rewrites the flash it would otherwise run from): no calls into flash code
#define OTA_RAM __attribute__((section(".data.ramfunc"), noinline, long_call, optimize("Os", "no-tree-loop-distribute-patterns")))
#define OTA_INL static inline __attribute__((always_inline))

namespace otaf {
const uint32_t APP = 0x2000;            // first byte of the sketch (after the bootloader)
const uint32_t PARAMS = 0x3FE00;        // saved control constants (Params.h): last 2 rows of the 256 KB flash
const uint32_t BAD = 0xFFFFFFFFu;

OTA_INL void nvmWait() { while (NVMCTRL->INTFLAG.bit.READY == 0) {} }
OTA_INL void nvmCmd(uint32_t cmd) { NVMCTRL->CTRLA.reg = NVMCTRL_CTRLA_CMDEX_KEY | cmd; nvmWait(); }
OTA_INL void eraseRow(uint32_t a) { NVMCTRL->ADDR.reg = a >> 1; nvmCmd(NVMCTRL_CTRLA_CMD_ER); }
// erase one 256-byte row and write it (4 pages of 64 bytes)
OTA_INL void writeRow(uint32_t a, const uint32_t* w) {
  NVMCTRL->CTRLB.bit.MANW = 1;
  eraseRow(a);
  volatile uint32_t* d = (volatile uint32_t*)a;
  for (int p = 0; p < 4; p++) {
    nvmCmd(NVMCTRL_CTRLA_CMD_PBC);
    for (int k = 0; k < 16; k++) *d++ = *w++;
    nvmCmd(NVMCTRL_CTRLA_CMD_WP);
  }
}
OTA_INL void flushCache() { nvmCmd(NVMCTRL_CTRLA_CMD_INVALL); }
OTA_INL uint32_t crcByte(uint32_t c, uint32_t b) {      // CRC-32 (IEEE, as zlib / MATLAB's crc32 here), bitwise
  c ^= b;
  for (int k = 0; k < 8; k++) c = (c >> 1) ^ (0xEDB88320u & (0u - (c & 1u)));
  return c;
}

// Unpack s[0..n) (LZSS: a flag byte, then 8 items, flag bit 1 = match b0 b1: offset (b0 | (b1 & 15) << 8) + 1,
// length (b1 >> 4) + 3; bit 0 = literal byte). Returns the unpacked length (BAD on a broken stream), *crc = its CRC.
// The first 256 bytes always go to row0 (the vector table, written last). write: rows 256.. go to the flash at APP.
OTA_RAM uint32_t decode(const uint8_t* s, uint32_t n, uint32_t maxOut, bool write, uint32_t* crc,
                        uint8_t* win, uint32_t* row0, uint32_t* row) {
  uint32_t i = 0, o = 0, c = 0xFFFFFFFFu;
  uint8_t* r0 = (uint8_t*)row0; uint8_t* r = (uint8_t*)row;
  while (i < n) {
    uint32_t f = s[i++];
    for (uint32_t b = 0; b < 8 && i < n; b++, f >>= 1) {
      uint32_t off = 0, len = 1;
      if (f & 1u) {
        if (i + 2 > n) return BAD;
        uint32_t b0 = s[i], b1 = s[i + 1]; i += 2;
        off = (b0 | ((b1 & 15u) << 8)) + 1; len = (b1 >> 4) + 3;
        if (off > o) return BAD;
      }
      for (uint32_t k = 0; k < len; k++) {
        uint8_t v = off ? win[(o - off) & 4095u] : s[i++];
        if (o >= maxOut) return BAD;
        win[o & 4095u] = v; c = crcByte(c, v);
        if (o < 256) r0[o] = v;
        else if (write) { r[o & 255u] = v; if ((o & 255u) == 255u) writeRow(APP + o - 255u, row); }
        o++;
      }
    }
  }
  if (write && o > 256 && (o & 255u)) {
    for (uint32_t k = o & 255u; k < 256; k++) r[k] = 0xFF;
    writeRow(APP + (o & ~255u), row);
  }
  *crc = ~c;
  return o;
}

// Never returns: rewrite the program from the staged image, then restart.
OTA_RAM void flashAndReset(const uint8_t* s, uint32_t n, uint32_t rawLen, uint32_t rawCrc) {
  __asm volatile("cpsid i" ::: "memory");
  uint8_t win[4096]; uint32_t row0[64], row[64];
  for (int attempt = 0; attempt < 3; attempt++) {
    eraseRow(APP);                      // from here a reset stays in the bootloader until the program is complete
    uint32_t c = 0, o = decode(s, n, rawLen, true, &c, win, row0, row);
    if (o != rawLen || c != rawCrc) continue;
    writeRow(APP, row0);
    flushCache();
    uint32_t k = 0xFFFFFFFFu; const volatile uint8_t* p = (const volatile uint8_t*)APP;
    for (uint32_t j = 0; j < rawLen; j++) k = crcByte(k, p[j]);
    if (~k == rawCrc) break;
  }
  __asm volatile("dsb 0xF" ::: "memory");
  SCB->AIRCR = (0x5FAul << SCB_AIRCR_VECTKEY_Pos) | SCB_AIRCR_SYSRESETREQ_Msk;
  __asm volatile("dsb 0xF" ::: "memory");
  for (;;) {}
}
}  // namespace otaf

class Ota {
 public:
  enum State : uint8_t { IDLE, RECEIVING, READY };
  State st = IDLE;
  uint32_t base = 0, csize = 0, rsize = 0, ccrc = 0, rcrc = 0, got = 0, lastData = 0;
  const char* fail = nullptr;
  bool busy() const { return st != IDLE; }

  // the running program: flash bytes from APP to the end of its initialised data (= the .bin file)
  static uint32_t imageEnd() { return (uint32_t)&__etext + ((uint32_t)&__data_end__ - (uint32_t)&__data_start__); }
  static uint32_t imageCrc() {
    uint32_t c = 0xFFFFFFFFu; const uint8_t* p = (const uint8_t*)otaf::APP;
    for (uint32_t a = otaf::APP; a < imageEnd(); a++) c = otaf::crcByte(c, *p++);
    return ~c;
  }
  static String hex(uint32_t v) { char b[9]; snprintf(b, sizeof b, "%08lx", (unsigned long)v); return String(b); }
  static String versionLine() {
    String b = FW_BUILD; b.replace("  ", " ");
    return String("ver ") + FW_NAME + " " + (imageEnd() - otaf::APP) + " " + hex(imageCrc()) + " " + b;
  }

  // "" = accepted, else the reason
  String begin(uint32_t cs, uint32_t rs, uint32_t cc, uint32_t rc) {
    if (cs < 16 || rs < 1024) return "usage";
    uint32_t b = (otaf::PARAMS - cs) & ~255u;
    if (cs >= otaf::PARAMS || b < ((imageEnd() + 255u) & ~255u)) return "too_big";   // would overwrite this program
    if (otaf::APP + rs > b) return "too_big";                                         // new program would reach it
    base = b; csize = cs; rsize = rs; ccrc = cc; rcrc = rc; got = 0; fill = 0; fail = nullptr;
    st = RECEIVING; lastData = millis();
    return "";
  }

  // one write of the data characteristic: 4-byte offset (little endian) + data
  void data(const uint8_t* v, int n) {
    if (st != RECEIVING || fail || n < 5) return;
    lastData = millis();
    uint32_t off = v[0] | (v[1] << 8) | (v[2] << 16) | ((uint32_t)v[3] << 24), len = n - 4;
    if (off + len <= got) return;                          // a repeat of something already stored
    if (off != got) { fail = "gap"; return; }
    uint8_t* rb = (uint8_t*)rowBuf;
    for (uint32_t k = 0; k < len; k++) {
      if (got >= csize) { fail = "too_long"; return; }
      rb[fill++] = v[4 + k]; got++;
      if (fill == 256) flushRow();
    }
  }

  // all data sent: check it. "" = ready to apply
  String finish() {
    if (st != RECEIVING) return st == READY ? "" : "not_started";
    if (fail) { st = IDLE; return fail; }
    if (got != csize) return String("short_") + got;
    if (fill) flushRow();
    otaf::flushCache();
    uint32_t c = 0xFFFFFFFFu; const uint8_t* p = (const uint8_t*)base;
    for (uint32_t k = 0; k < csize; k++) c = otaf::crcByte(c, p[k]);
    if (~c != ccrc) { st = IDLE; return "bad_crc"; }
    uint8_t win[4096]; uint32_t r0[64], r[64]; uint32_t dc = 0;
    uint32_t o = otaf::decode((const uint8_t*)base, csize, rsize, false, &dc, win, r0, r);
    if (o != rsize || dc != rcrc) { st = IDLE; return "bad_image"; }
    uint32_t sp = r0[0], rv = r0[1];                       // vector table: stack pointer, reset handler
    if (sp < 0x20000000u || sp > 0x20008000u || !(rv & 1u) || rv < otaf::APP || rv >= otaf::APP + rsize) { st = IDLE; return "not_a_program"; }
    st = READY;
    return "";
  }

  void apply() { otaf::flashAndReset((const uint8_t*)base, csize, rsize, rcrc); }

  void abort() { st = IDLE; }
  // call from loop(): a transfer with no data for 30 s is dropped (e.g. the PC went away)
  void tick() {
    if (st == RECEIVING && millis() - lastData > 30000) { st = IDLE; say("firmware update cancelled: no data for 30 s"); }
  }
  String statusLine() const {
    const char* s = st == IDLE ? "idle" : st == RECEIVING ? "receiving" : "ready";
    return String("ota ") + s + " " + got + "/" + csize + (fail ? String(" ") + fail : String(""));
  }

 private:
  uint32_t rowBuf[64];
  uint32_t fill = 0;
  void flushRow() {
    uint32_t start = got - fill;
    uint8_t* rb = (uint8_t*)rowBuf;
    for (uint32_t k = fill; k < 256; k++) rb[k] = 0xFF;
    otaf::writeRow(base + start, rowBuf);
    fill = 0;
  }
};

// ver | ota | ota begin <csize> <rawsize> <ccrc> <rawcrc> (hex) | ota end | ota apply | ota abort
bool otaCommand(Ota& u, const String& w, const String& c) {
  if (w == "ver") { say(Ota::versionLine()); reply(true, "ver", ""); return true; }
  if (w != "ota") return false;
  String a = c.length() > 3 ? c.substring(4) : String(""); a.trim();
  String sub = a; int sp = a.indexOf(' '); if (sp > 0) sub = a.substring(0, sp);
  if (!sub.length() || sub == "status") { say(u.statusLine()); reply(true, "ota", ""); }
  else if (sub == "begin") {
    if (!otaSafe()) { reply(false, "ota", "lock_first"); return true; }
    uint32_t v[4]; int k = 0; String r = a.substring(sp + 1); r.trim();
    while (k < 4 && r.length()) {
      int s2 = r.indexOf(' '); String t = s2 > 0 ? r.substring(0, s2) : r;
      v[k++] = strtoul(t.c_str(), nullptr, 16);
      r = s2 > 0 ? r.substring(s2 + 1) : String(""); r.trim();
    }
    if (k < 4) { reply(false, "ota", "usage"); return true; }
    String why = u.begin(v[0], v[1], v[2], v[3]);
    if (why.length()) { reply(false, "ota", why); return true; }
    say(String("ota receiving ") + v[0] + " bytes at 0x" + String(u.base, HEX)); reply(true, "ota", "");
  } else if (sub == "end") {
    String why = u.finish();
    if (why.length()) { reply(false, "ota", why); return true; }
    say("ota ready"); reply(true, "ota", "");
  } else if (sub == "apply") {
    if (u.st != Ota::READY) { reply(false, "ota", "not_ready"); return true; }
    if (!otaSafe()) { reply(false, "ota", "lock_first"); return true; }
    say("ota applying: restarting with the new firmware"); reply(true, "ota", "");
    otaBeforeApply();
    u.apply();
  } else if (sub == "abort") { u.abort(); reply(true, "ota", ""); }
  else reply(false, "ota", "usage");
  return true;
}
