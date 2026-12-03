# Firmware with the zeros of 2026-12-03 10:59 (offset shins, new left hip servo)

Built 2026-12-03 11:02. **Not installed.** The robot still runs `08fe5b14` (the same program with the zeros of 2026-12-02 21:29 as its defaults; the zeros in use are the ones saved on the robot from the app).

| | |
|---|---|
| File | `biped_walker_set18_Bd48_zeros_20261203_1059.bin`, 144,124 bytes (md5 `40dda52c5e4e82b471a24c443a01b36b`) |
| Build | `arduino-cli compile --fqbn arduino:samd:nano_33_iot --build-property "compiler.cpp.extra_flags=-DGAIT_TABLES=18" firmware/biped_walker` |
| Gait table | set 18, `bal_Bd48 legScale 1.00 lqr 6.00 arc 30` (48 mm step); the table name was read out of the binary |
| Zeros in `config.h` | `{1315, 1467, 1198, 1467}` (left hip, left knee, right hip, right knee), from `zeros_for_firmware.txt` (copy here) |
| Change | left hip +33 us (3.0 deg back) after its servo was replaced; before: `{1282, 1467, 1198, 1467}` on the robot, `{1282, 1467, 1209, 1489}` in the last build |
| Code | the working tree of 2026-12-03 (as `08fe5b14`: one-leg centring with the foot-down release; all new loops off by default) |

## Installing

Too large for Bluetooth (limit about 139 KB): USB, with the Nano out of the carrier.

1. `arduino-cli upload -p COM7 --fqbn arduino:samd:nano_33_iot --input-file <this .bin>`
2. A USB upload erases the settings saved on the robot, so the zeros above become the ones in use.
3. Read back `ver` **and** the `tables` line: it must say `bal_Bd48`.
4. The IMU orientation has to be calibrated again (`o`, robot lying flat on its front) before it will unlock.

## Not checked

This build has not run on the robot. A plain build without `-DGAIT_TABLES=18` gives table set 1 (142,852 bytes): do not install that one.
