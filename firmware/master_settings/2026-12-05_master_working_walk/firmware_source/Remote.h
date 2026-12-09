// Remote.h - Bluetooth LE command link for the PC controller (pc_controller/SPEC.md), built-in NINA module,
// Nordic UART Service: the PC writes text lines to RX, the robot sends replies / telemetry on TX (notify).
// The same file is in biped_walker and biped_walker_pid (gapMs, 2026-11-26, is in biped_walker only).
//
// Outgoing lines are split into 20-byte notifications (the default BLE packet) and QUEUED: one packet is sent per
// poll(), at least PACKET_GAP_MS apart. Packets closer than ~50 ms were sometimes lost on the bench
// (2026-11-14, MATLAB on Windows: the 2nd packet of a line sent 20 ms after the 1st never arrived; 70 ms+ was fine),
// and waiting inside send() would stall the 200 Hz control loop.
// Keep frequent messages (telemetry) to one packet (<= 19 characters + newline).
#pragma once
#include <Arduino.h>
#include <ArduinoBLE.h>

class Remote;
static Remote* g_remote = nullptr;     // for the write-event callback

class Remote {
 public:
  // every write from the PC, as it arrives (inside BLE.poll): two commands written between two polls used to
  // overwrite each other in the characteristic (bench, 2026-11-14: 'back' lost to a keep-alive 12 ms later)
  static void onWritten(BLEDevice, BLECharacteristic c) { if (g_remote) g_remote->absorb(c.value(), c.valueLength()); }
  // binary data characteristic (firmware update, Ota.h): each write goes straight to onData
  typedef void (*DataFcn)(const uint8_t* v, int n);
  DataFcn onData = nullptr;
  static void onDataWritten(BLEDevice, BLECharacteristic c) { if (g_remote && g_remote->onData) g_remote->onData(c.value(), c.valueLength()); }
  void absorb(const uint8_t* v, int n) {
    for (int i = 0; i < n; i++) {
      char ch = (char)v[i];
      if (ch == '\n' || ch == '\r') { if (buf.length()) { lines[(head + count) % LN] = buf; if (count < LN) count++; buf = ""; } }
      else if (buf.length() < 60) buf += ch;
    }
  }
  bool ok = false;
  uint32_t dropped = 0;            // packets dropped because the queue was full
  static const uint32_t PACKET_GAP_MS = 70;
  uint32_t gapMs = PACKET_GAP_MS;  // gap in use: bb get (biped_walker flight recorder) may lower it for its download

  bool begin(const char* name) {
    if (!BLE.begin()) { ok = false; return false; }
    BLE.setLocalName(name); BLE.setDeviceName(name);
    BLE.setAdvertisedService(uart);
    uart.addCharacteristic(rx); uart.addCharacteristic(tx); uart.addCharacteristic(dat);
    g_remote = this; rx.setEventHandler(BLEWritten, onWritten); dat.setEventHandler(BLEWritten, onDataWritten);
    BLE.addService(uart);
    BLE.advertise();
    ok = true;
    return true;
  }
  // call often: services the radio and sends at most one queued packet
  void poll() {
    if (!ok) return;
    BLE.poll();
    if (qn && millis() - lastPkt >= gapMs) {
      if (connected()) tx.writeValue((const uint8_t*)q[qh].c_str(), q[qh].length());
      qh = (qh + 1) % QN; qn--; lastPkt = millis();
    }
  }
  bool connected() { if (!ok) return false; BLEDevice c = BLE.central(); return c && c.connected(); }
  String address() { return ok ? BLE.address() : String("-"); }
  void clearQueue() { qn = 0; qh = 0; }
  bool idle() const { return qn == 0; }   // nothing waiting: telemetry is only sent then, so replies never queue behind it

  // next complete text line written by the PC (without the line end); false if none yet
  bool readLine(String& out) {
    if (!ok) return false;                 // lines are collected by onWritten()
    if (!count) return false;
    out = lines[head]; head = (head + 1) % LN; count--;
    return true;
  }

  // queue one text line for the PC (split into 20-byte packets, sent by poll())
  void send(const String& s) {
    if (!ok || !connected()) return;
    String m = s + "\n";
    int need = (m.length() + 19) / 20;
    if (qn + need > QN) { dropped++; return; }     // whole line or nothing (a half line would corrupt the next one)
    for (unsigned i = 0; i < m.length(); i += 20) { q[(qh + qn) % QN] = m.substring(i, min(m.length(), i + 20)); qn++; }
  }
  int room() const { return QN - qn; }    // free packets in the queue

 private:
  BLEService uart{"6E400001-B5A3-F393-E0A9-E50E24DCCA9E"};
  BLECharacteristic rx{"6E400002-B5A3-F393-E0A9-E50E24DCCA9E", BLEWrite | BLEWriteWithoutResponse, 64};
  BLECharacteristic tx{"6E400003-B5A3-F393-E0A9-E50E24DCCA9E", BLENotify, 64};
  BLECharacteristic dat{"6E400004-B5A3-F393-E0A9-E50E24DCCA9E", BLEWrite, 244};   // PC -> robot binary (write with response)
  String buf;
  static const int LN = 8;
  String lines[LN]; int head = 0, count = 0;
  static const int QN = 48;          // ~3.4 s of packets: room for calibration / tuning printouts
  String q[QN]; int qh = 0, qn = 0;
  uint32_t lastPkt = 0;
};
