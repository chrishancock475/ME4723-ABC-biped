"""shake_probe.py measure | frames | supply | joints  - experiments on the servo shake (2026-11-28).

The shake: with constant commands the servos hunt at 22 to 35 Hz (gyro pitch rate 20 to 45 deg/s rms in the 15-45 Hz
band, against 0.1 to 0.3 when quiet). Each experiment records 2.6 s with the robot's flight recorder (100 Hz) and prints
the 15-45 Hz content of the pitch rate and its strongest line. Nothing here cuts the servos by itself.

  measure   one recording of the robot as it is
  frames    the servo frame period: 20 ms (normal), 30 ms, 12.5 ms, back to 20 ms (needs firmware command fr)
  supply    the servos' 5 V off for 3 s and on again (the carrier's boost converter; needs firmware command pm), then a
            recording. The servos go limp for those 3 s: hold the robot.
  joints    one joint powered at a time at its rest-pose angle, the others limp: HOLD THE ROBOT IN THE AIR. Finds the
            servo that hunts. Ends with h (all servos on, rest pose).
Over Bluetooth (bleak; the PC app must be closed). Log: logs_cam/probe_<stamp>_serial.log
"""
import asyncio
import sys
import time
from pathlib import Path

import numpy as np

import bb_fetch
import smv_ble

HERE = Path(__file__).resolve().parent
ZERO = {"lh": (1389, -1), "lk": (1533, +1), "rh": (1417, +1), "rk": (1511, -1)}      # zero pulse, direction (config.h)
REST = {"lh": 7.5, "lk": 0.0, "rh": -7.5, "rk": 0.0}


def band(rows):
    x = np.array([r["rate_dps"] for r in rows], float); n = len(x)
    w = np.hanning(n); X = np.fft.rfft((x - x.mean()) * w); f = np.fft.rfftfreq(n, 0.01); a = 2 * np.abs(X) / w.sum()
    m = (f >= 15) & (f <= 45)
    return float(np.sqrt((a[m] ** 2).sum() / 2)), float(f[m][a[m].argmax()]), float(x.std())


async def record(R, base, label):
    await R.ask("bb arm", r"^(ok bb|err bb)", 3.0)
    await asyncio.sleep(2.7)
    await R.send("bb stop"); await asyncio.sleep(0.3)
    info = await bb_fetch.fetch(R)
    rows = bb_fetch.save(info, f"{base}_{label}_bb")
    if len(rows) < 100:
        print(f"  {label:26s} too few samples ({len(rows)})", flush=True); return None
    rms, fpk, sd = band(rows)
    q = [len({r[k] for r in rows}) for k in ("qLh", "qLk", "qRh", "qRk")]
    print(f"  {label:26s} 15-45 Hz: {rms:5.1f} deg/s rms, strongest {fpk:4.1f} Hz | rate sd {sd:5.1f} | battery {R.batt[-1] if R.batt else '?'} V | "
          f"commands {'constant' if max(q) == 1 else 'CHANGING'} | {'SHAKING' if rms > 5 else 'quiet'}", flush=True)
    return rms


async def main(what):
    base = str(HERE / "logs_cam" / f"probe_{time.strftime('%Y%m%d_%H%M%S')}")
    R = smv_ble.Robot(base + "_serial.log")
    await R.connect()
    try:
        await asyncio.sleep(1.0)
        if what == "measure":
            await record(R, base, "as_it_is")
        elif what == "frames":
            await record(R, base, "frame_20ms")
            for us in (30000, 12500, 20000):
                print("  ", await R.ask(f"fr {us}", r"^(fr \d+|err)", 3.0), flush=True)
                await asyncio.sleep(1.5)
                await record(R, base, f"frame_{us / 1000:g}ms")
        elif what == "supply":
            await record(R, base, "before")
            print("  pm:", await R.ask("pm", r"^pm ", 3.0))
            print("  ", await R.ask("pm b0", r"^boost off", 4.0), flush=True)
            await asyncio.sleep(3.0)
            print("  ", await R.ask("pm b1", r"^boost on", 4.0), flush=True)
            await asyncio.sleep(2.0)
            print("  pm:", await R.ask("pm", r"^pm ", 3.0))
            await record(R, base, "after_5V_off_on")
        elif what == "joints":
            for j in ("lh", "lk", "rh", "rk"):
                z, d = ZERO[j]
                us = z + d * REST[j] * 2000.0 / 180.0
                await R.ask("h", r"^(ok h|err h)", 3.0); await asyncio.sleep(1.0)     # all on, then only this one
                print("  ", await R.ask(f"sa {j} {(us - 1500.0) / (d * 2000.0 / 180.0):.2f}", r"^(ok|err) sa", 3.0), flush=True)
                await asyncio.sleep(1.5)
                await record(R, base, f"only_{j}")
            await R.ask("h", r"^(ok h|err h)", 3.0)
            print("  all servos on again (rest pose)")
    finally:
        await R.close()
        print("  log: " + base + "_serial.log")


if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in ("measure", "frames", "supply", "joints"):
        sys.exit(__doc__)
    asyncio.run(main(sys.argv[1]))
