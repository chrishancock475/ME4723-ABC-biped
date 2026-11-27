"""shake_record.py  - short powered hold with the flight recorder, to diagnose shaking servos (robot HELD IN THE AIR).

    py -3 shake_record.py [--passive]

--passive only listens (no r; x only if the telemetry shows shaking). Default, from limp (or the locked rest pose):
r (servos on, rest pose), record 2.6 s at 100 Hz, x (limp) at once, then read
the loop timer (lt) and download the recording. Servos are powered for about 4 s. Prints the shake frequency seen by
the gyro, whether the commanded angles were steady, the worst control tick and the battery reading.
Output: logs_cam/shake_<stamp>_bb.csv / .json / _serial.log
"""
import asyncio
import math
import statistics
import sys
import time
import winsound
from pathlib import Path

import bb_fetch
import smv_ble

HERE = Path(__file__).resolve().parent
PASSIVE = "--passive" in sys.argv      # only listen: no r; x only if the robot is seen shaking


async def main():
    base = HERE / "logs_cam" / f"shake_{time.strftime('%Y%m%d_%H%M%S')}"
    R = smv_ble.Robot(str(base) + "_serial.log")
    await R.connect()
    try:
        await asyncio.sleep(1.0)
        tl = [ln for ts, ln in R.lines if ln.startswith("T")]
        letter = tl[-1][1] if tl else "?"
        print(f"  state letter {letter}, pitch {R.pitch:+.1f}, roll {R.roll:+.1f}, battery {R.batt[-1] if R.batt else '?'} V (servos off)", flush=True)
        await R.ask("lt", r"max tick \d+", 6.0)                 # reset the loop timer
        if letter in ("X", "F") and not PASSIVE:
            print("  r ->", await R.ask("r", r"^(ok r|err r)", 3.0), flush=True)
        t_on = time.time()
        await asyncio.sleep(1.2)
        print("  bb arm ->", await R.ask("bb arm", r"^(ok bb|err bb)", 3.0), flush=True)
        n0 = len(R.lines)
        await asyncio.sleep(2.7)
        vb = R.batt[-1] if R.batt else None
        await R.send("bb stop")
        pv = [int(ln.split(",")[1]) / 10 for ts, ln in R.lines[n0:] if ln.startswith("T")]
        spread = (max(pv) - min(pv)) if pv else 0.0
        if PASSIVE and spread < 0.5:
            print(f"  passive: telemetry pitch spread {spread:.1f} deg over the recording -> quiet, servos left as they are; battery {vb} V", flush=True)
        else:
            await R.send("x")
            await asyncio.sleep(0.5)
            print(f"  x sent {time.time() - t_on:.1f} s after the start (pitch spread {spread:.1f} deg); battery with the servos on {vb} V", flush=True)
        winsound.Beep(1500, 120)
        winsound.Beep(1500, 120)
        lt = await R.ask("lt", r"max tick \d+", 6.0)
        print("  lt:", lt, flush=True)
        info = await bb_fetch.fetch(R)
        rows = bb_fetch.save(info, str(base) + "_bb")
    finally:
        if not PASSIVE:
            try:
                await R.send("x")
            except Exception:      # noqa: BLE001
                pass
        await R.close()
    if len(rows) < 50:
        print("  too few samples", len(rows))
        return
    t = [r["t_s"] for r in rows]
    for k in ("pitch_deg", "roll_deg", "rate_dps"):
        v = [r[k] for r in rows]
        print(f"  {k}: mean {statistics.mean(v):+.2f}, sd {statistics.pstdev(v):.2f}, min {min(v):+.2f}, max {max(v):+.2f}")
    for k in ("qLh", "qLk", "qRh", "qRk"):
        v = [r[k] for r in rows]
        print(f"  commanded {k}: {min(v):+.2f}..{max(v):+.2f} deg ({len(set(v))} different values)")
    print("  states:", sorted(set(r["state"] for r in rows)), " sample spacing ms:",
          min(round(1000 * (b - a)) for a, b in zip(t, t[1:])), "..", max(round(1000 * (b - a)) for a, b in zip(t, t[1:])))
    # spectrum of the pitch rate (100 Hz samples): strongest lines above 2 Hz
    x = [r["rate_dps"] for r in rows]
    m = statistics.mean(x)
    x = [a - m for a in x]
    n = len(x)
    spec = []
    for kf in range(1, n // 2):
        f = kf * 100.0 / n
        re = sum(x[i] * math.cos(2 * math.pi * kf * i / n) for i in range(n))
        im = sum(x[i] * math.sin(2 * math.pi * kf * i / n) for i in range(n))
        spec.append((2 * math.hypot(re, im) / n, f))
    top = sorted(spec, reverse=True)[:6]
    print("  pitch-rate spectrum, strongest lines:", ", ".join(f"{f:.1f} Hz ({a:.1f} deg/s)" for a, f in top))
    print("  first 0.5 s of pitch rate:", " ".join(f"{r['rate_dps']:+.0f}" for r in rows[:50]))
    print("  log base:", base)


asyncio.run(main())
