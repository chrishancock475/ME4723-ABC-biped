"""neutral_offsets.py [--k-scale K] [--wait 4] [--samples 5]  - measure the robot standing still, side-on to the camera
(robot facing image LEFT, left leg's stickers visible): camera leg angles vs true vertical, the IMU's pitch, and the
commanded joint angles -> the body's true pitch, the IMU offset and the passive lean.

thigh / shin angles: green -> yellow / yellow -> red sticker lines, from straight down, + = bottom toward image left
(= the robot's front). Body pitch from the camera = thigh angle - commanded left hip angle (q, + = thigh forward),
+ = leaning forward. IMU offset = IMU pitch - camera body pitch. Assumes the camera is level (on the floor).
--k-scale: none = locked rest pose, balance off (the passive lean); a number = unlock with that balance gain.
"""
import argparse
import asyncio
import math
import statistics as st
import subprocess
import sys
import time
from pathlib import Path

import cv2

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import smv_ble  # noqa: E402
import straighten_leg as sl  # noqa: E402
import track_joints as tj  # noqa: E402

FRAME = HERE / "logs_cam" / "neutral.jpg"


def leg_angles(prev):
    subprocess.run([sys.executable, str(HERE / "grab_frame.py"), str(FRAME), "1"], capture_output=True)
    img = cv2.imread(str(FRAME))
    M = tj.load_markers()
    pts = {}
    for n in ("H", "K", "F"):
        c = sl.blobs(img, M[n])
        if not c:
            return None, prev
        pts[n] = min(c, key=lambda b: math.hypot(b[0] - prev[n][0], b[1] - prev[n][1]))[:2]

    def ang(a, b):
        dx, dy = pts[b][0] - pts[a][0], pts[b][1] - pts[a][1]
        return math.degrees(math.atan2(-dx, dy))
    return (ang("H", "K"), ang("K", "F")), pts


async def main(a):
    prev = {"H": tuple(a.h), "K": tuple(a.k), "F": tuple(a.f)}
    R = smv_ble.Robot(str(HERE / "logs_cam" / f"neutral_{time.strftime('%Y%m%d_%H%M%S')}_serial.log"))
    await R.connect()
    ka = asyncio.create_task(R.keepalive())
    try:
        await R.ask("i", r"^(ok i|err i)")
        await asyncio.sleep(0.5)
        if R.state in ("LIMP", "FALLEN"):
            print("  r ->", await R.ask("r", r"^(ok r|err r)"))
        await asyncio.sleep(1.0)
        qlh = float((await R.ask("pget rp_lh", r"^pv rp_lh ")).split()[2])
        qlk = float((await R.ask("pget rp_lk", r"^pv rp_lk ")).split()[2])
        if a.k_scale is not None:
            print(f"  pset k_scale {a.k_scale:g} ->", await R.ask(f"pset k_scale {a.k_scale:g}", r"^(ok pset|err pset)"))
            print("  u ->", await R.ask("u", r"^(ok u|err u)"))
            # balancing: the commanded hip angle is the gait's start pose plus corrections; read it from the Q stream
            await asyncio.sleep(1.5)
            if R.qlines == 0:                 # tq toggles: only send it when the stream is off
                await R.ask("tq", r"^(ok tq|err tq)")
        print(f"  let go now - measuring in {a.wait:g} s", flush=True)
        await asyncio.sleep(a.wait)
        rows = []
        for i in range(a.samples):
            m, prev = leg_angles(prev)
            p, r = R.pitch, R.roll
            qh = qlh
            if a.k_scale is not None and R.last_q:
                qh = R.last_q[0]
            if m is None:
                print("  stickers not found")
                continue
            thigh, shin = m
            body = thigh - qh
            rows.append((thigh, shin, p, r, body))
            print(f"  #{i + 1}: thigh {thigh:+5.1f}  shin {shin:+5.1f}  | IMU pitch {p:+5.1f} roll {r:+5.1f}"
                  f" | commanded hip {qh:+.1f} -> body pitch (camera) {body:+5.1f}  IMU-camera {p - body:+5.1f}", flush=True)
            await asyncio.sleep(0.8)
        if rows:
            f = lambda k: st.mean(x[k] for x in rows)
            print(f"\n  MEAN: thigh {f(0):+.1f}, shin {f(1):+.1f} (knee {f(1) - f(0):+.1f} vs commanded {qlk:+.1f});"
                  f" IMU pitch {f(2):+.1f}, roll {f(3):+.1f}; body pitch from the camera {f(4):+.1f};"
                  f" IMU offset (IMU - camera) {f(2) - f(4):+.1f} deg")
    finally:
        if a.k_scale is not None:
            await R.send("h")
            await asyncio.sleep(1.5)
            await R.send("l")
            await R.ask("pset k_scale 1", r"^(ok pset|err pset)")
        ka.cancel()
        await R.close()


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--k-scale", type=float, default=None)
    ap.add_argument("--wait", type=float, default=4.0)
    ap.add_argument("--samples", type=int, default=5)
    ap.add_argument("--h", type=float, nargs=2, default=[297, 160])
    ap.add_argument("--k", type=float, nargs=2, default=[240, 290])
    ap.add_argument("--f", type=float, nargs=2, default=[318, 383])
    asyncio.run(main(ap.parse_args()))
