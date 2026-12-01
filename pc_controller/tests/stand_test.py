"""stand_test.py [--k-scale 0] [--seconds 5] [--max-tilt 30]  - unlock and stand (no walking) with the balance gain
set to --k-scale (0 = balance off), watching the tilt; records the camera. Separates "the balance pushes the wrong way"
(falls only with the balance on) from "the pose itself is unstable" (falls either way).
Afterwards it downloads the robot's flight recorder (bb_fetch.py: 100 Hz pitch, joints and corrections of the last
2.56 s) to <base>_bb.csv; --no-bb skips it (the download takes about 20 s).
"""
import argparse
import asyncio
import subprocess
import sys
import time
import winsound
from pathlib import Path

import bb_fetch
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
        if a.p_trim is not None:
            print(f"  pset p_trim {a.p_trim:g} ->", await R.ask(f"pset p_trim {a.p_trim:g}", r"^(ok pset|err pset)"))
        for kv in a.pset:                           # extra live parameters (left as set: put them back by hand or restart)
            name, val = kv.split("=")
            print(f"  pset {name} {val} ->", await R.ask(f"pset {name} {val}", r"^(ok pset|err pset)"))
        print(f"  start: battery {R.batt[-1] if R.batt else '?'} V, state {R.state}, pitch {R.pitch:+.1f}", flush=True)
        for _ in range(3):                       # operator: hands ready
            winsound.Beep(1200, 150)
            await asyncio.sleep(0.6)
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
        if not a.no_bb:      # flight recorder (firmware from 2026-11-26): the last 2.56 s at 100 Hz; the next unlock clears it
            try:
                await asyncio.sleep(0.8)          # it stops 0.5 s after the fall / x / h
                info = await bb_fetch.fetch(R)
                bb_fetch.save(info, str(base) + "_bb")
                for ln in info["summary"]:
                    print("  recorder: " + ln)
                print("  recorder: " + str(base) + "_bb.csv", flush=True)
            except Exception as e:      # noqa: BLE001
                print("  no flight recording:", e, flush=True)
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
    ap.add_argument("--pset", action="append", default=[], help="extra parameter, name=value (repeatable)")
    ap.add_argument("--p-trim", type=float, default=None, help="pitch trim for the balance [deg] (firmware p_trim): the pitch the "
                    "robot reads standing in the start pose with the balance off; not sent when left out")
    ap.add_argument("--k-scale", type=float, default=0.0)
    ap.add_argument("--seconds", type=float, default=5.0)
    ap.add_argument("--max-tilt", type=float, default=30.0)
    ap.add_argument("--no-bb", action="store_true", help="skip the flight recorder download (about 20 s)")
    asyncio.run(run(ap.parse_args()))
