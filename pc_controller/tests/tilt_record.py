"""tilt_record.py [--seconds 20] [--k-scale 1]  - balance on, robot held in the air and tilted by hand at its own pace;
records IMU pitch and the commanded joints (Q stream) and fits how each joint's command moves with pitch.
Expected from the gain tables: d(hip q)/d(pitch) > 0 (thigh forward when leaning forward), d(knee q)/d(pitch) < 0.
"""
import argparse
import asyncio
import time
import winsound
from pathlib import Path

import numpy as np

import smv_ble

HERE = Path(__file__).resolve().parent


async def run(a):
    R = smv_ble.Robot(str(HERE / "logs_cam" / f"tilt_record_{time.strftime('%Y%m%d_%H%M%S')}_serial.log"))
    await R.connect()
    ka = asyncio.create_task(R.keepalive())
    data = []
    try:
        await R.ask("i", r"^(ok i|err i)")
        await asyncio.sleep(0.5)
        if R.state in ("LIMP", "FALLEN"):
            await R.ask("r", r"^(ok r|err r)")
            await asyncio.sleep(2.0)
        await asyncio.sleep(1.5)
        if R.qlines == 0:
            await R.ask("tq", r"^(ok tq|err tq)")
        await R.ask(f"pset k_scale {a.k_scale:g}", r"^(ok pset|err pset)")
        await R.ask("pset fall_p 60", r"^(ok pset|err pset)")       # hand tilts may pass 45 deg
        print("  u ->", await R.ask("u", r"^(ok u|err u)"), flush=True)
        await asyncio.sleep(2.0)
        winsound.Beep(1200, 250)
        print(f"  recording {a.seconds:g} s - tilt forward / back at your own pace", flush=True)
        t0 = time.time()
        while time.time() - t0 < a.seconds:
            if R.last_q:
                data.append((time.time() - t0, R.pitch, R.roll, *R.last_q))
            await asyncio.sleep(0.05)
        winsound.Beep(800, 900)
        print("  done - you can put it down", flush=True)
    finally:
        await R.send("h")
        await asyncio.sleep(1.5)
        await R.send("l")
        await R.ask("pset k_scale 1", r"^(ok pset|err pset)")
        await R.ask("pset fall_p 45", r"^(ok pset|err pset)")
        ka.cancel()
        await R.close()
    D = np.array(data)
    if len(D) < 20:
        print("not enough data")
        return
    p = D[:, 1]
    print(f"\n  pitch range {p.min():+.1f} .. {p.max():+.1f} deg, roll {D[:, 2].min():+.1f} .. {D[:, 2].max():+.1f}")
    for i, n in enumerate(["L hip", "L knee", "R hip", "R knee"]):
        q = D[:, 3 + i]
        slope = np.polyfit(p, q, 1)[0] if np.ptp(p) > 3 else float("nan")
        print(f"  {n}: command range {q.min():+6.1f} .. {q.max():+6.1f}   d(q)/d(pitch) {slope:+.3f}")
    print("  expected: hips +, knees - (balance correcting AGAINST the lean)")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--seconds", type=float, default=20)
    ap.add_argument("--k-scale", type=float, default=1.0)
    asyncio.run(run(ap.parse_args()))
