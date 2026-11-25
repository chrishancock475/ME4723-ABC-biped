"""sign_test.py [--k-scale 1]  - check the balance controller's signs on the real robot, held in the air.

The robot is unlocked (balance standing, joint stream on). The person holding it follows the prompts: level 3 s,
tilt FORWARD (toes down) 3 s, level 3 s, tilt BACK 3 s. For each phase the script reports the IMU pitch and how each
commanded joint angle moved relative to the level phase. Expected from the gain tables (gait_tables.h, du = -K x,
q = TH_CAD - th): leaning forward -> both hips q UP (thigh forward, ~+0.1 deg per deg, up to +0.3) and the knees q
DOWN (~-0.1 per deg, up to -0.6); leaning back -> the opposite. The IMU must read + pitch when tilted forward.
"""
import argparse
import asyncio
import statistics as st
import time
import winsound
from pathlib import Path

import smv_ble

HERE = Path(__file__).resolve().parent


async def run(a):
    R = smv_ble.Robot(str(HERE / "logs_cam" / f"sign_test_{time.strftime('%Y%m%d_%H%M%S')}_serial.log"))
    await R.connect()
    ka = asyncio.create_task(R.keepalive())
    samples = {}
    try:
        await R.ask("i", r"^(ok i|err i)")
        await asyncio.sleep(0.5)
        if R.state in ("LIMP", "FALLEN"):
            print("  r ->", await R.ask("r", r"^(ok r|err r)"))
            await asyncio.sleep(2.0)
        await asyncio.sleep(1.5)
        if R.qlines == 0:
            await R.ask("tq", r"^(ok tq|err tq)")
        print(f"  pset k_scale {a.k_scale:g} ->", await R.ask(f"pset k_scale {a.k_scale:g}", r"^(ok pset|err pset)"))
        print("  HOLD THE ROBOT IN THE AIR. Unlocking in 3 s...", flush=True)
        await asyncio.sleep(3.0)
        print("  u ->", await R.ask("u", r"^(ok u|err u)"), flush=True)
        await asyncio.sleep(2.5)                      # glide to the start pose + balance fade-in
        beeps = {"LEVEL": 1, "FORWARD": 2, "BACK": 3}
        for phase, secs in (("LEVEL", 3), ("FORWARD (toes down) ~15-20 deg", 3), ("LEVEL again", 3), ("BACK ~15-20 deg", 3)):
            print(f"  >>> {phase} now", flush=True)
            for _ in range(beeps[phase.split()[0]]):          # 1 beep level, 2 forward, 3 back
                winsound.Beep(1200, 150)
                await asyncio.sleep(0.08)
            await asyncio.sleep(1.0)                  # time to move
            t0, buf = time.time(), []
            while time.time() - t0 < secs - 1.0:
                if R.last_q:
                    buf.append((R.pitch, *R.last_q))
                await asyncio.sleep(0.05)
            samples[phase.split()[0]] = buf
        print("  done - you can put it down", flush=True)
        winsound.Beep(800, 900)
    finally:
        await R.send("h")
        await asyncio.sleep(1.5)
        await R.send("l")
        await R.ask("pset k_scale 1", r"^(ok pset|err pset)")
        ka.cancel()
        await R.close()
    lvl = samples.get("LEVEL", [])
    if not lvl:
        print("no data (joint stream?)")
        return
    base = [st.mean(x[i] for x in lvl) for i in range(5)]
    print(f"\n  level: pitch {base[0]:+.1f}, q = {[round(v, 1) for v in base[1:]]}")
    names = ["L hip", "L knee", "R hip", "R knee"]
    for ph in ("FORWARD", "BACK"):
        s = samples.get(ph, [])
        if not s:
            continue
        m = [st.mean(x[i] for x in s) for i in range(5)]
        dp = m[0] - base[0]
        print(f"  {ph:8s}: IMU pitch {m[0]:+.1f} ({dp:+.1f} vs level)   " +
              "   ".join(f"{n} {m[i + 1] - base[i + 1]:+5.1f}" for i, n in enumerate(names)))
    print("  expected for FORWARD: IMU pitch +, hips +, knees - (BACK: the reverse)")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--k-scale", type=float, default=1.0)
    asyncio.run(run(ap.parse_args()))
