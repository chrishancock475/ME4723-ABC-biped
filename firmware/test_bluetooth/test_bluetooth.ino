// test_bluetooth.ino - bench test of the Arduino Nano 33 IoT's BUILT-IN Bluetooth LE (u-blox NINA-W102 module),
// with the ArduinoBLE library. The board advertises as "ABC-Biped" with the Nordic UART Service (NUS), which phone
// terminal apps understand:
//   Android: "Serial Bluetooth Terminal" (Kai Morich) - Devices > Bluetooth LE > ABC-Biped, or "nRF Connect"
//   iPhone : "Bluefruit Connect" (Adafruit) - connect > UART, or "nRF Connect" / "LightBlue"
// Open the Serial Monitor at 115200 baud (line ending "Newline") to watch the test from the computer side.
//
// Send from the phone:
//   ping        -> "pong" + the board's uptime (round trip check)
//   imu         -> accelerometer reading and tilt from the on-board IMU (proves BLE + IMU together)
//   burst N     -> N numbered messages as fast as possible (default 100), then the rate in messages/s
//   rssi        -> signal strength the board sees from the phone [dBm]
//   hb on|off   -> heartbeat message every second (range / dropout test: walk away with the phone)
//   led on|off  -> switch the board LED (proves commands get through)
//   anything else is echoed back as "echo: ..."
// Text typed in the Serial Monitor is sent to the phone (two-way check).
//
// Optional: TEST_SERIAL1 1 also bridges USB Serial <-> Serial1 (pins 0/1) for an external HC-05 / HM-10 module,
// which is what the walker firmware listens to for wireless commands.
#include <ArduinoBLE.h>
#include <Wire.h>

#define TEST_SERIAL1 0
const char* NAME = "ABC-Biped";

BLEService uart("6E400001-B5A3-F393-E0A9-E50E24DCCA9E");
BLECharacteristic rxChar("6E400002-B5A3-F393-E0A9-E50E24DCCA9E", BLEWrite | BLEWriteWithoutResponse, 64);
BLECharacteristic txChar("6E400003-B5A3-F393-E0A9-E50E24DCCA9E", BLENotify, 64);

bool heartbeat = false; uint32_t lastHb = 0, connectedAt = 0, rxCount = 0, txCount = 0;
String usbLine;

// ---------------------------------------------------------------- tiny IMU read (LSM6DS3 at 0x6A, +-4 g)
bool imuOk = false;
void imuBegin() {
  Wire.begin();
  Wire.beginTransmission(0x6A); Wire.write(0x0F); Wire.endTransmission(false);
  Wire.requestFrom(0x6A, 1); uint8_t who = Wire.available() ? Wire.read() : 0;
  imuOk = who == 0x69 || who == 0x6A || who == 0x6C;     // LSM6DS3 / LSM6DS3TR-C / LSM6DSOX
  if (imuOk) { Wire.beginTransmission(0x6A); Wire.write(0x12); Wire.write(0x44); Wire.endTransmission();
               Wire.beginTransmission(0x6A); Wire.write(0x10); Wire.write(0x48); Wire.endTransmission(); }
}
bool imuAcc(float a[3]) {
  if (!imuOk) return false;
  Wire.beginTransmission(0x6A); Wire.write(0x28); if (Wire.endTransmission(false) != 0) return false;
  if (Wire.requestFrom(0x6A, 6) != 6) return false;
  for (int i = 0; i < 3; i++) { uint8_t lo = Wire.read(), hi = Wire.read(); a[i] = (int16_t)(lo | (hi << 8)) * 0.000122f; }
  return true;
}

// ---------------------------------------------------------------- send (BLE notifications are max 20 bytes by default:
// split longer text so it also works with phones that keep the default MTU)
void send(const String& s) {
  String m = s + "\n";
  for (unsigned i = 0; i < m.length(); i += 20) {
    String part = m.substring(i, min(m.length(), i + 20));
    txChar.writeValue((const uint8_t*)part.c_str(), part.length());
    BLE.poll();
  }
  txCount++;
  Serial.print("  -> phone: "); Serial.println(s);
}

void handle(String c) {
  c.trim(); String lc = c; lc.toLowerCase();
  Serial.print("  <- phone: "); Serial.println(c);
  rxCount++;
  if (lc == "ping") send("pong " + String(millis()) + " ms");
  else if (lc == "imu") {
    float a[3];
    if (imuAcc(a)) {
      float pitch = atan2f(a[0], sqrtf(a[1] * a[1] + a[2] * a[2])) * RAD_TO_DEG;
      float roll = atan2f(a[1], a[2]) * RAD_TO_DEG;
      send("acc " + String(a[0], 2) + " " + String(a[1], 2) + " " + String(a[2], 2) + " g");
      send("tilt X " + String(pitch, 1) + " Y " + String(roll, 1) + " deg");
    } else send("IMU not answering");
  } else if (lc.startsWith("burst")) {
    int n = lc.length() > 5 ? lc.substring(5).toInt() : 100; if (n <= 0 || n > 2000) n = 100;
    uint32_t t0 = millis();
    for (int i = 1; i <= n; i++) { String m = String(i) + "\n"; txChar.writeValue((const uint8_t*)m.c_str(), m.length()); BLE.poll(); }
    float s = (millis() - t0) / 1000.0f;
    send(String(n) + " msgs in " + String(s, 2) + " s = " + String(n / max(s, 0.001f), 0) + "/s");
  } else if (lc == "rssi") send("rssi " + String(BLE.rssi()) + " dBm");
  else if (lc == "hb on") { heartbeat = true; send("heartbeat on"); }
  else if (lc == "hb off") { heartbeat = false; send("heartbeat off"); }
  else if (lc == "led on") { digitalWrite(LED_BUILTIN, HIGH); send("LED on"); }
  else if (lc == "led off") { digitalWrite(LED_BUILTIN, LOW); send("LED off"); }
  else send("echo: " + c);
}

void setup() {
  Serial.begin(115200);
  uint32_t t0 = millis(); while (!Serial && millis() - t0 < 4000) {}
#if TEST_SERIAL1
  Serial1.begin(9600);      // HC-05 / HM-10 default
#endif
  pinMode(LED_BUILTIN, OUTPUT);
  imuBegin();
  Serial.println("Bluetooth LE test - Nano 33 IoT built-in NINA module");
  Serial.println(String("IMU: ") + (imuOk ? "found" : "NOT found (the BLE test still works)"));
  if (!BLE.begin()) {
    Serial.println("FAIL: BLE.begin() failed. The NINA module did not start: update its firmware");
    Serial.println("      (Arduino IDE: Tools > Firmware Updater, or 'arduino-fwuploader') and try again.");
    while (true) { digitalWrite(LED_BUILTIN, (millis() / 100) % 2); }
  }
  BLE.setLocalName(NAME); BLE.setDeviceName(NAME);
  BLE.setAdvertisedService(uart);
  uart.addCharacteristic(rxChar); uart.addCharacteristic(txChar);
  BLE.addService(uart);
  BLE.advertise();
  Serial.println("PASS: BLE started. Board address " + BLE.address() + ", advertising as \"" + String(NAME) + "\"");
  Serial.println("Connect with a phone app (see the top of this file), then send: ping, imu, burst 100, rssi, hb on, led on");
}

void loop() {
  BLE.poll();
  BLEDevice central = BLE.central();
  static bool wasConnected = false;
  bool conn = central && central.connected();
  if (conn && !wasConnected) {
    connectedAt = millis(); rxCount = txCount = 0;
    Serial.println("PASS: phone connected: " + central.address());
    digitalWrite(LED_BUILTIN, HIGH);
  } else if (!conn && wasConnected) {
    Serial.println("disconnected after " + String((millis() - connectedAt) / 1000.0f, 1) + " s (" + String(rxCount) + " received, " + String(txCount) + " sent)");
    digitalWrite(LED_BUILTIN, LOW); heartbeat = false;
  }
  wasConnected = conn;
  if (!conn) { digitalWrite(LED_BUILTIN, (millis() / 1000) % 2); }   // slow blink while advertising

  if (conn && rxChar.written()) {
    int n = rxChar.valueLength(); const uint8_t* v = rxChar.value();
    String s; for (int i = 0; i < n; i++) s += (char)v[i];
    // a phone may send several lines in one write
    int a = 0; while (a < (int)s.length()) { int b = s.indexOf('\n', a); if (b < 0) b = s.length(); String part = s.substring(a, b); if (part.length()) handle(part); a = b + 1; }
  }
  if (conn && heartbeat && millis() - lastHb >= 1000) { lastHb = millis(); send("hb " + String((millis() - connectedAt) / 1000) + " s rssi " + String(BLE.rssi())); }

  // Serial Monitor -> phone
  while (Serial.available()) {
    char ch = Serial.read();
    if (ch == '\n' || ch == '\r') { if (usbLine.length()) { if (conn) send(usbLine); else Serial.println("(not connected - nothing sent)");
#if TEST_SERIAL1
      Serial1.println(usbLine);
#endif
      usbLine = ""; } }
    else if (usbLine.length() < 120) usbLine += ch;
  }
#if TEST_SERIAL1
  while (Serial1.available()) Serial.write(Serial1.read());
#endif
}
