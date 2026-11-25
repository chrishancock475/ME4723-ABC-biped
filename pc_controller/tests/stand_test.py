"""stand_test.py [--k-scale 0] [--seconds 5] [--max-tilt 30]  - unlock and stand (no walking) with the balance gain
set to --k-scale (0 = balance off), watching the tilt; records the camera. Separates "the balance pushes the wrong way"
(falls only with the balance on) from "the pose itself is unstable" (falls either way).
"""
import argparse
import asyncio
import subprocess
import sys
import time
from pathlib import Path

import smv_ble

HERE = Path(__file__).resolve().parent


async def run(a):
    stamp = time.strftime('%Y%m%d_%H%M%S')
    base = HERE / "logs_cam" / f"stand_k{a.k_scale:g}_{stamp}"
    cam = subprocess.Popen([sys.executable, str(HERE / "track_joints.py"), "record", "--out", str(base), "--camera", "1",
                            "--seconds", str(a.seconds + 20)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    R = smv_ble.Robot(str(base) + "_serial.log")
    await R.connect()
    ka = asyncio.create_task(R.keepalive())
    stopped = False
    try:
        await R.ask("i", r"^(ok i|err i)")
        await asyncio.sleep(0.5)
        if R.state in ("LIMP", "FALLEN"):
            print("  r ->", await R.ask("r", r"^(ok r|err r)"))
            await asyncio.sleep(2.0)
        print("  pset k_scale", a.k_scale, "->", await R.ask(f"pset k_scale {a.k_scale:g}", r"^(ok pset|err pset)"))
        print(f"  start: battery {R.batt[-1] if R.batt else '?'} V, state {R.state}, pitch {R.pitch:+.1f}", flush=True)
        r = await R.ask("u", r"^(ok u|err u)")
        print("  u ->", r, flush=True)
        t0 = time.time()
        trace = []
        while r == "ok u" and time.time() - t0 < a.seconds:
            trace.append((time.time() - t0, R.pitch, R.roll))
            if abs(R.pitch) > a.max_tilt or abs(R.roll) > a.max_tilt or any("fall" in e for _, e in R.events):
                await R.send("x")
                stopped = True
                print(f"  *** E-STOP at {time.time() - t0:.2f} s: pitch {R.pitch:+.1f} roll {R.roll:+.1f}", flush=True)
                break
            await asyncio.sleep(0.1)
        for t, p, rl in trace[::5]:
            print(f"   {t:5.2f} s  pitch {p:+6.1f}  roll {rl:+6.1f}")
        if not stopped:
            await R.send("h")
            await asyncio.sleep(2.0)
            await R.send("l")
            await asyncio.sleep(0.4)
            print(f"  stood {a.seconds} s; end pitch {R.pitch:+.1f}", flush=True)
    finally:
        try:
            await R.ask("pset k_scale 1", r"^(ok pset|err pset)")
            print("  k_scale back to 1")
        except Exception:      # noqa: BLE001
            pass
        ka.cancel()
        await R.close()
        Path(str(base) + ".stop_rec").write_text("stop")
        try:
            cam.wait(15)
        except subprocess.TimeoutExpired:
            cam.kill()
        print("  video: " + str(base) + ".mp4")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--k-scale", type=float, default=0.0)
    ap.add_argument("--seconds", type=float, default=5.0)
    ap.add_argument("--max-tilt", type=float, default=30.0)
    asyncio.run(run(ap.parse_args()))
