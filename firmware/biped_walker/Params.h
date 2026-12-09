// Params.h - control constants that can be changed and SAVED without USB (pc_controller: Tuning window, or any
// Bluetooth / serial terminal). The same file is in biped_walker and biped_walker_pid.
//
// Each sketch lists its tunable values in a table (name -> variable). config.h gives the start values ("defaults");
// values saved with psave live in the Nano's own flash and are loaded at every start-up, so they replace config.h.
//   plist            every value, one "pv <name> <value>" line each, then "pend <count> <saved|unsaved>"
//   pget <name>      one value                        pset <name> <value>   change it now (RAM only)
//   psave            store all values in flash        pload                 back to the stored values
//   pdef             back to config.h (RAM only; psave to keep)
// Uploading a sketch over USB erases the flash (bossac -e), so the stored values go back to config.h then. Before
// an upload, copy them into config.h (the PC app's Tuning window exports the lines). A firmware update over
// Bluetooth (Ota.h) KEEPS them.
//
// Storage: the SAMD21's NVM controller, the last 2 rows (512 bytes) of the 256 KB flash, outside the sketch and
// outside the area Ota.h stages updates in (until 2026-11-17 they were inside the sketch image). Values are stored with a
// hash of their name, so a value is only loaded into a parameter with the same name (a firmware with a changed table
// keeps whatever still matches). No library needed.
#pragma once
#include <Arduino.h>

struct ParamDef {
  const char* name;          // <= 7 characters, so "pv <name> <value>" fits one 20-byte BLE packet
  void* p;                   // the variable
  char type;                 // 'f' float, 'b' bool, 'u' uint32_t
  float lo, hi;              // allowed range for pset
  bool live;                 // true: may change while balancing / walking. false: only while not balancing
};

// last 2 flash rows (erased by a USB upload -> no valid block -> config.h). The sketch must stay below this address.
static const volatile uint8_t* const PARAM_FLASH = (const volatile uint8_t*)0x3FE00;

class ParamStore {
 public:
  static const int MAXP = 62;                 // (512 - 16) / 8: how many values the flash block holds
  static const int MAXT = 112;                // how many the table may hold (2026-12-02: it had grown to 71 and the last 9, notch_q among
                                              // them, answered unknown_name). Entries past MAXP work with pset / pget and are NOT saved by psave.
  static const uint32_t MAGIC = 0x50434241;   // "ABCP"
  const ParamDef* tab = nullptr;
  int n = 0;
  bool dirty = false;        // changed since the last load / save
  bool fromFlash = false;    // the start-up values came from flash

  void begin(const ParamDef* t, int count) {
    tab = t; n = min(count, MAXT);
    for (int i = 0; i < n; i++) def[i] = get(i);   // the values right now = config.h defaults
  }
  int find(String name) const {
    name.trim(); name.toLowerCase();
    for (int i = 0; i < n; i++) if (name == tab[i].name) return i;
    return -1;
  }
  float get(int i) const {
    switch (tab[i].type) {
      case 'b': return *(bool*)tab[i].p ? 1.0f : 0.0f;
      case 'u': return (float)*(uint32_t*)tab[i].p;
      default: return *(float*)tab[i].p;
    }
  }
  // false if outside the allowed range (nothing changed)
  bool set(int i, float v) {
    if (isnan(v) || v < tab[i].lo || v > tab[i].hi) return false;
    switch (tab[i].type) {
      case 'b': *(bool*)tab[i].p = v >= 0.5f; break;
      case 'u': *(uint32_t*)tab[i].p = (uint32_t)lroundf(v); break;
      default: *(float*)tab[i].p = v;
    }
    dirty = true;
    return true;
  }
  void restoreDefaults() { for (int i = 0; i < n; i++) set(i, def[i]); dirty = true; }
  float defaultOf(int i) const { return def[i]; }

  // about 6 significant digits, no trailing zeros
  static String fmt(float v) {
    if (isnan(v)) return "nan";
    float a = fabsf(v);
    if (a >= 1e6f || (a == floorf(a) && a < 1e6f)) return String((long)lroundf(v));
    int d = 5 - (int)floorf(log10f(a)); d = constrain(d, 1, 7);
    String s = String(v, d);
    while (s.endsWith("0")) s.remove(s.length() - 1);
    if (s.endsWith(".")) s.remove(s.length() - 1);
    return s;
  }
  String line(int i) const { return String("pv ") + tab[i].name + " " + fmt(get(i)); }

  // ---- flash
  // load the stored block; returns how many values were applied (-1: no valid block)
  int load() {
    Block b; const volatile uint32_t* src = (const volatile uint32_t*)PARAM_FLASH;
    uint32_t* dst = (uint32_t*)&b;
    for (unsigned k = 0; k < sizeof(Block) / 4; k++) dst[k] = src[k];
    if (b.magic != MAGIC || b.count > MAXP || b.crc != crc(b)) return -1;
    int applied = 0;
    for (uint32_t e = 0; e < b.count; e++) {
      for (int i = 0; i < n; i++) if (hash(tab[i].name) == b.e[e].h) { if (set(i, b.e[e].v)) applied++; break; }
    }
    dirty = false; fromFlash = true;
    return applied;
  }
  // takes ~25 ms with the CPU stalled: call only while the robot is not walking
  bool save() {
    Block b; memset(&b, 0, sizeof b);
    b.magic = MAGIC; b.count = min(n, MAXP);
    for (int i = 0; i < (int)b.count; i++) { b.e[i].h = hash(tab[i].name); b.e[i].v = get(i); }
    b.crc = crc(b);
    nvmErase(PARAM_FLASH); nvmErase(PARAM_FLASH + 256);
    nvmWrite(PARAM_FLASH, (const uint32_t*)&b, sizeof(Block) / 4);
    Block r; const volatile uint32_t* src = (const volatile uint32_t*)PARAM_FLASH;   // read back
    for (unsigned k = 0; k < sizeof(Block) / 4; k++) ((uint32_t*)&r)[k] = src[k];
    bool ok = memcmp(&r, &b, sizeof b) == 0;
    if (ok) dirty = false;
    return ok;
  }

 private:
  struct Entry { uint32_t h; float v; };
  struct Block { uint32_t magic, count, crc, spare; Entry e[MAXP]; };
  static_assert(sizeof(Block) == 512, "parameter block must be 2 flash rows");
  float def[MAXT];

  static uint32_t hash(const char* s) {     // FNV-1a
    uint32_t h = 2166136261u; while (*s) { h ^= (uint8_t)*s++; h *= 16777619u; } return h;
  }
  static uint32_t crc(const Block& b) {
    uint32_t h = 2166136261u; const uint8_t* p = (const uint8_t*)&b.e[0];
    for (unsigned k = 0; k < b.count * sizeof(Entry) && k < sizeof(b.e); k++) { h ^= p[k]; h *= 16777619u; }
    return h ^ b.count;
  }
  static void nvmWait() { while (NVMCTRL->INTFLAG.bit.READY == 0) {} }
  static void nvmErase(const volatile void* row) {
    NVMCTRL->ADDR.reg = ((uint32_t)row) / 2;                       // word address
    NVMCTRL->CTRLA.reg = NVMCTRL_CTRLA_CMDEX_KEY | NVMCTRL_CTRLA_CMD_ER; nvmWait();
  }
  static void nvmWrite(const volatile void* to, const uint32_t* from, uint32_t words) {
    NVMCTRL->CTRLB.bit.MANW = 1;                                   // manual page writes
    volatile uint32_t* d = (volatile uint32_t*)to;
    while (words) {
      NVMCTRL->CTRLA.reg = NVMCTRL_CTRLA_CMDEX_KEY | NVMCTRL_CTRLA_CMD_PBC; nvmWait();   // clear the page buffer
      for (int k = 0; k < 16 && words; k++, words--) *d++ = *from++;                   // 64-byte page
      NVMCTRL->CTRLA.reg = NVMCTRL_CTRLA_CMDEX_KEY | NVMCTRL_CTRLA_CMD_WP; nvmWait();  // write the page
    }
  }
};
