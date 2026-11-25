"""straighten_leg.py [--leg L] [--hip0 12.5] [--knee0 0]  - step a hung leg 1 deg at a time until the camera sees the
thigh pointing straight down and the shin in line with it (Bluetooth, raw sa servo angles).

Angles are measured on the stickers: thigh = green -> yellow, shin = yellow -> red, from TRUE vertical (the camera's
roll is taken from the long, horizontal front edge of the shelf). Forward = image left (robot facing left).
Prints the final sa angles and the matching zero pulses (us) for config.h.
"""
import argparse
import asyncio
import math
import subprocess
import sys
from pathlib import Path

import cv2
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import smv_ble  # noqa: E402
import track_joints as tj  # noqa: E402

FRAME = HERE / "logs_cam" / "straighten.jpg"
US_PER_DEG = 2000.0 / 180.0


def camera_roll(img):
    """angle of the longest near-horizontal line (shelf edge) [deg, + = line's right end lower]"""
    g = cv2.Canny(cv2.cvtColor(img, cv2.COLOR_BGR2GRAY), 60, 160)
    lines = cv2.HoughLinesP(g, 1, np.pi / 720, 120, minLineLength=img.shape[1] * 0.5, maxLineGap=8)
    best = None
    for x1, y1, x2, y2 in (lines[:, 0] if lines is not None else []):
        a = math.degrees(math.atan2(y2 - y1, x2 - x1))
        ln = math.hypot(x2 - x1, y2 - y1)
        if abs(a) < 8 and (best is None or ln > best[0]):
            best = (ln, a)
    return best[1] if best else 0.0


def blobs(img, spec, min_area=20):
    hsv = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)
    m = None
    for lo, hi in spec["ranges"]:
        k = cv2.inRange(hsv, np.array(lo, np.uint8), np.array(hi, np.uint8))
        m = k if m is None else m | k
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    n, _, st, ce = cv2.connectedComponentsWithStats(m, 8)
    return [(ce[i][0], ce[i][1], st[i, 4]) for i in range(1, n) if st[i, 4] >= min_area
            and min(st[i, 2], st[i, 3]) / max(st[i, 2], st[i, 3]) > 0.4]


def measure(prev):
    subprocess.run([sys.executable, str(HERE / "grab_frame.py"), str(FRAME), "1"], capture_output=True)
    img = cv2.imread(str(FRAME))
    M = tj.load_markers()
    pts = {}
    for n in ("H", "K", "F"):
        c = blobs(img, M[n])
        if not c:
            return None, prev
        pts[n] = min(c, key=lambda b: math.hypot(b[0] - prev[n][0], b[1] - prev[n][1]))[:2]
    roll = camera_roll(img)

    def ang(a, b):      # from straight down, + = bottom end toward image LEFT (robot forward), roll removed
        dx, dy = pts[b][0] - pts[a][0], pts[b][1] - pts[a][1]
        return math.degrees(math.atan2(-dx, dy)) + roll
    return (ang("H", "K"), ang("K", "F"), roll), pts


async def main(a):
    prev = {"H": tuple(a.h), "K": tuple(a.k), "F": tuple(a.f)}
    jh, jk = ("lh", "lk") if a.leg == "L" else ("rh", "rk")
    R = smv_ble.Robot(str(HERE / "logs_cam" / "straighten_serial.log"))
    await R.connect()
    hip, knee = a.hip0, a.knee0
    await R.ask(f"sa {jh} {hip:g}", r"^(ok sa|err sa)")
    await R.ask(f"sa {jk} {knee:g}", r"^(ok sa|err sa)")
    for c in a.pre:                      # e.g. move the other leg out of the way first
        print("  " + c, "->", await R.ask(c, r"^(ok|err) "))
    await asyncio.sleep(1.0)
    sign = {"hip": None, "knee": None}   # which way a + step moves the measured angle (found on the first step)
    for phase in ("hip", "knee"):
        last = None
        for step in range(40):
            m, prev = measure(prev)
            if m is None:
                print("  stickers not found - stopping")
                break
            thigh, shin, roll = m
            err = thigh if phase == "hip" else shin
            print(f"  {phase}: sa {jh} {hip:5.1f}  sa {jk} {knee:5.1f}  ->  thigh {thigh:+5.1f}  shin {shin:+5.1f} deg"
                  f"  (camera roll {roll:+.1f})", flush=True)
            if abs(err) <= 0.5:
                break
            if abs(err) > a.max_err:
                print(f"  {phase}: angle {err:+.1f} beyond {a.max_err} deg - stopping (wrong sticker or wrong way)")
                break
            if last is not None and sign[phase] is None and abs(err - last[0]) > 0.4:
                sign[phase] = 1.0 if (err - last[0]) * last[1] > 0 else -1.0
                print(f"  ({phase}: a + step moves the angle {'+' if sign[phase] > 0 else '-'})")
            # first guess: a + step (joint forward) moves the bottom toward the robot's front
            # sg: how the measured angle moves for a + step. A + step swings the bottom toward the robot's front;
            # the angle is + toward image LEFT, so sg = +1 when the robot faces left, -1 when it faces right.
            sg = sign[phase] if sign[phase] is not None else (1.0 if a.forward == "left" else -1.0)
            d = (-1.0 if err > 0 else 1.0) * sg          # step so the angle moves toward 0
            if abs(err) < 1.0:
                d *= 0.5
            last = (err, d)
            if phase == "hip":
                hip += d
                await R.ask(f"sa {jh} {hip:g}", r"^(ok sa|err sa)")
            else:
                knee += d
                await R.ask(f"sa {jk} {knee:g}", r"^(ok sa|err sa)")
            await asyncio.sleep(0.8)
    # report the zero pulses these angles mean (dir from the firmware's sa: + = the joint's + way)
    print(f"\nfinal: sa {jh} {hip:g}, sa {jk} {knee:g}")
    print(f"pulses: {jh} {1500 + a.dir_h * hip * US_PER_DEG:.0f} us, {jk} {1500 + a.dir_k * knee * US_PER_DEG:.0f} us")
    await R.close()


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--leg", default="L")
    ap.add_argument("--hip0", type=float, default=12.5)
    ap.add_argument("--knee0", type=float, default=0.0)
    ap.add_argument("--dir-h", type=int, default=-1, help="config.h SERVO_DIR of the hip (left -1)")
    ap.add_argument("--dir-k", type=int, default=1, help="config.h SERVO_DIR of the knee (left +1)")
    ap.add_argument("--h", type=float, nargs=2, default=[287, 48], help="green sticker start position (px)")
    ap.add_argument("--k", type=float, nargs=2, default=[241, 225], help="yellow sticker start position (px)")
    ap.add_argument("--f", type=float, nargs=2, default=[218, 437], help="red sticker start position (px)")
    ap.add_argument("--pre", nargs="*", default=[], help="commands sent first, e.g. 'sa lh 27'")
    ap.add_argument("--max-err", type=float, default=20.0, help="stop if the measured angle gets beyond this")
    ap.add_argument("--forward", choices=["left", "right"], default="left", help="robot forward in the image")
    asyncio.run(main(ap.parse_args()))
