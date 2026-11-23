# Hardware test sketches (Nano 33 IoT)

> **Bench results on the team's board (2026-11-14)**
> - **IMU:** this board has an **LSM6DSOX** (chip ID 0x6C), not an LSM6DS3. All the sketches now accept it.
>   - `test_imu` passes 12/12: self-test on all axes, 1.01 g, noise 0.7 mg / 0.02 dps, gyro bias under 0.7 dps.
> - **Bluetooth:** the NINA Bluetooth module was on firmware 1.4.8, which is too old for ArduinoBLE 2.x.
>   - It was updated to **3.0.2** with arduino-fwuploader 2.4.1: `arduino-fwuploader firmware flash -b arduino:samd:nano_33_iot -a COM3 -m NINA@3.0.2`.
>   - `test_bluetooth` then starts and advertises as ABC-Biped.
> - **Walker firmware:** booted and checked over USB with no servos attached.
>   - Motor Carrier, IMU and Bluetooth all start, and it boots LOCKED.
>   - Every command reply was correct, telemetry ran at 20 Hz, and there was about 1 loop overrun per 20 s.
>   - The board read its own Serial1 output back as commands, so Serial1 is now off by default (`USE_SERIAL1`).
> - **Gyro calibration** (`test_imu`, command `c`; log `gyro_calibration_2026-11-14.log`):
>   - Bias: 0.60 / −0.18 / 0.23 °/s, noise about 0.02 °/s, at 28.7 °C.
>   - Scale: X 1.0168, Y 0.9864, Z 1.0027. Two 90° turns per axis, agreeing within 0.4%.
>   - The scale is now applied in both walkers' `Imu.h` (`GYRO_SCALE` in `config.h`).
> - **Not yet tested:** the PC-to-robot Bluetooth link (the PC's Bluetooth was off), the servos, and the IMU orientation calibration (`o`).

Two stand-alone sketches to check the board before running the walker firmware. Neither one drives a servo, so they are safe with the Motor Carrier attached or not.

## `test_imu`: accelerometer and gyroscope

**Run it:**
```bash
arduino-cli compile --fqbn arduino:samd:nano_33_iot test_imu
```
```bash
arduino-cli upload --fqbn arduino:samd:nano_33_iot -p COM5 test_imu
```
Replace `COM5` with your port. Then open the Serial Monitor at **115200** baud with **Newline** line endings. It runs the automatic tests on start-up.

| Key | Test | What passes |
|---|---|---|
| `a` | All the automatic tests below | |
| `s` | **Built-in self-test.** The chip applies an internal force to each sensor | Accel 90–1700 mg and gyro 150–700 dps change on every axis (datasheet limits) |
| `r` | **Still check.** Leave the board flat and untouched for 3 s | Gravity 0.93–1.07 g; gyro bias within ±10 dps; noise < 5 mg and < 0.5 dps; temperature reads sensibly |
| `f` | **Six-face test.** Turn the board so each face points up in turn, holding each still about 1 s. It detects the faces itself | Each axis offset within ±60 mg and scale within 3% of 1 g |
| `t` | **Gyro vs accelerometer.** Hold still 2 s, tilt about 90°, hold still | The integrated gyro angle matches the gravity-based angle within 8% (checks the gyro scale) |
| `p` | **Live stream** for Tools > Serial Plotter (ax ay az in g, gx gy gz in dps) | Look for a clean response when you move the board |

Every test prints PASS/FAIL lines and a summary.

## `test_bluetooth`: built-in Bluetooth LE

**Library:** it needs **ArduinoBLE**:
```bash
arduino-cli lib install ArduinoBLE
```

**What it does:** the board advertises as **ABC-Biped**, using the Nordic UART Service.

**Phone apps:**
- Android: **Serial Bluetooth Terminal** (choose Bluetooth LE) or **nRF Connect**.
- iPhone: **Bluefruit Connect** (UART) or **nRF Connect**.

**What to check, in order:**
1. The Serial Monitor shows `PASS: BLE started` and the board address. If it shows `BLE.begin() failed`, update the NINA module firmware: in the Arduino IDE, Tools > Firmware Updater.
2. The phone finds **ABC-Biped** and connects. The Serial Monitor shows `PASS: phone connected`, and the LED goes steady.
3. Send `ping`: it replies `pong`. Send `led on` / `led off`: the LED follows.
4. Send `imu`: it replies with the accelerometer reading and tilt, which shows the IMU and BLE working together.
5. Send `burst 100`: it shows how many messages per second get through.
6. Send `rssi`, then `hb on`, and walk away with the phone. It sends a heartbeat every second; note the distance where the heartbeats stop.
7. Type in the Serial Monitor: the text appears on the phone.

**Note:** the walker firmware (`biped_walker` / `biped_walker_pid`) does **not** use the built-in BLE yet. It only takes wireless commands through an external HC-05 / HM-10 module on Serial1 (pins 0/1). To test such a module, set `TEST_SERIAL1 1` in `test_bluetooth.ino`; it then bridges the Serial Monitor to Serial1 at 9600 baud.
