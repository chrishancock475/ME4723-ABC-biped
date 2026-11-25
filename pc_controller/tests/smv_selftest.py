"""Self-test of the SMV tools (track_joints.py, compare_smv.py) without the robot or a camera.

  py -3 smv_selftest.py

Renders synthetic marker videos of one leg following a known command with a known lag, writes the matching
smv_run.ps1-style serial log, runs track_joints.py analyse + compare_smv.py, and checks:
  1. t8 gait: angles recovered, lag found, tracking PASS;
  2. t5 steps with the knee servo reversed: the direction check must FAIL.
Output in logs_cam/selftest/ (ignored by Git).
"""
import json
import math
import re
import os
import subprocess
import sys
from pathlib import Path

import cv2
import numpy as np

HERE = Path(__file__).resolve().parent
OUT = HERE / "logs_cam" / "selftest"
LAG = 0.12          # pure delay camera + servo [s]
TAU = 0.03          # servo first-order lag [s]
PX_MM = 2.0         # 0.5 mm/px
T0 = 1795000000.0   # fake PC unix time of the start


def rest():
    return {"qLh": 7.5, "qLk": 0.0, "qRh": -7.5, "qRk": 0.0}


def plan_t8():
    ev = [(1.0, "#", "sync wiggle")]
    def q(t):
        c = rest()
        if 1.5 <= t < 2.1 or 2.9 <= t < 3.5:
            c["qLh"] = 12.5
        if t >= 7.0 and t < 7.0 + 3.2 * 4:
            ph = 2 * math.pi * (t - 7.0) / 3.2
            c["qLh"] = 7.5 + 35 * math.sin(ph)
            c["qLk"] = min(0.0, -40 * math.sin(ph + 1.2) - 10)
            c["qRh"] = -7.5 - 35 * math.sin(ph)
        return c
    ev += [(4.5, ">", "h"), (5.0, "#", "BEGIN t8"), (5.5, ">", "u"), (6.0, ">", "w"), (7.0 + 3.2 * 4, ">", "s"),
           (25.0, "#", "END t8")]
    return q, ev, 26.0, "t8", lambda t: "standing" if t < 6.5 or t > 7.0 + 3.2 * 4 + 1.0 else "walking"


def plan_t5():
    seq = [(1.5, "qLh", 12.5), (2.1, "qLh", 7.5), (2.9, "qLh", 12.5), (3.5, "qLh", 7.5)]
    t = 6.0
    for v in (-25.0,):
        seq.append((t, "qRh", v)); t += 1.5
    for v in (12.5, 2.5, 22.5, -7.5, 7.5):
        seq.append((t, "qLh", v)); t += 2.0
    seq.append((t, "qRh", -7.5)); t += 1.5
    seq.append((t, "qLh", 30.0)); t += 1.5
    for v in (-5.0, -15.0, -30.0, 5.0, 0.0):
        seq.append((t, "qLk", v)); t += 2.0
    seq.append((t, "qLh", 7.5)); t += 1.5
    end = t + 1.0

    def q(tt):
        c = rest()
        for ts, j, v in seq:
            if tt >= ts:
                c[j] = v
        return c
    ev = [(1.0, "#", "sync wiggle"), (4.5, ">", "h"), (5.0, "#", "BEGIN t5")] + [(ts, ">", f"q {['qLh','qLk','qRh','qRk'].index(j)} {v}") for ts, j, v in seq] \
         + [(end, "#", "END t5")]
    return q, ev, end + 1.0, "t5", lambda t: "standing"


def make(name, plan, reverse_knee=False):
    q, ev, dur, test, gait = plan()
    base = OUT / f"smv_{test}_L_{name}"
    OUT.mkdir(parents=True, exist_ok=True)
    W, H = 800, 700
    vw = cv2.VideoWriter(str(base) + ".mp4", cv2.VideoWriter_fourcc(*"mp4v"), 30, (W, H))
    fr = open(str(base) + "_frames.csv", "w", newline="")
    fr.write("frame,unix_s\n")
    rng = np.random.default_rng(1)
    meas = rest()
    dt = 1 / 30.0
    sub = 10
    n = int(dur * 30)
    for i in range(n):
        t = i * dt
        for k in range(sub):                                  # servo low-pass on the delayed command
            c = q(t - LAG + (k + 1) * dt / sub)
            for j in meas:
                meas[j] += (c[j] - meas[j]) * (dt / sub) / TAU if TAU > 0 else c[j] - meas[j]
        th, tk = meas["qLh"], meas["qLk"] * (-1 if reverse_knee else 1)
        img = np.full((H, W, 3), 128, np.uint8)
        img += rng.integers(0, 6, img.shape, dtype=np.uint8)
        Hp = np.array([400.0, 250.0])
        K = Hp + 100 * PX_MM * np.array([math.sin(math.radians(th)), math.cos(math.radians(th))])
        F = K + 80 * PX_MM * np.array([math.sin(math.radians(th + tk)), math.cos(math.radians(th + tk))])
        cv2.line(img, tuple(Hp.astype(int)), tuple(K.astype(int)), (90, 90, 90), 14)
        cv2.line(img, tuple(K.astype(int)), tuple(F.astype(int)), (90, 90, 90), 12)
        for p, col in (((400, 90), (255, 0, 0)), ((400, 170), (255, 0, 0)), (Hp, (0, 255, 0)), (K, (0, 255, 255)), (F, (0, 0, 255))):
            cv2.circle(img, (int(round(p[0])), int(round(p[1]))), 7, col, -1, cv2.LINE_AA)
        vw.write(img)
        fr.write(f"{i},{T0 + t + 0.004 * rng.random():.4f}\n")
    vw.release()
    fr.close()
    (Path(str(base) + "_meta.json")).write_text(json.dumps({"camera": -1, "width": W, "height": H, "frames": n, "fps": 30,
                                                           "leg": "L", "forward": "right", "markers": None}))
    (Path(str(base) + "_run.json")).write_text(json.dumps({"test": test, "leg": "L", "result": "PASS-RUN", "reason": ""}))
    lines = []
    for k in range(int(dur * 20)):
        t = k * 0.05
        c = q(t)
        st = "RUN" if test == "t8" and 5.5 < t < 7.0 + 3.2 * 4 + 3 else ("CAL" if test == "t5" else "HOLD")
        row = f"{50000 + int(t * 1000)},{st},{gait(t)},0.000,0.00,0.10,0.0,0.05," + ",".join(f"{c[j]:.1f}" for j in ("qLh", "qLk", "qRh", "qRk")) + ",0,0,0,0"
        lines.append((T0 + t + 0.002 + 0.006 * rng.random(), "<", row))
    lines += [(T0 + t, d, s) for t, d, s in ev]
    lines += [(T0 + 0.5, "<", "ok i"), (T0 + 0.6, "<", "x, battery 3.95 V")]
    lines.sort(key=lambda x: x[0])
    with open(str(base) + "_serial.log", "w", encoding="utf-8") as f:
        for t, d, s in lines:
            f.write(f"{int(t * 1000)} {d} {s}\n")
    return base


def run(base):
    env = {**os.environ, "SMV_MARKERS": str(base) + "_no_markers.json"}   # default colors, not the robot's picked ones
    subprocess.run([sys.executable, str(HERE / "track_joints.py"), "analyse", str(base)], check=True, env=env)
    out = subprocess.run([sys.executable, str(HERE / "compare_smv.py"), str(base)], check=True, capture_output=True, text=True).stdout
    print(out)
    return out


def main():
    fails = []
    b = make("gait", plan_t8)
    out = run(b)
    m = re.search(r"Total lag, camera \+ servo \(sync wiggle\) \| (\d+) ms", out)
    lag = int(m.group(1)) / 1000 if m else None
    if lag is None or abs(lag - (LAG + TAU)) > 0.04:
        fails.append(f"t8: lag {lag} vs expected about {LAG + TAU:.2f}")
    for nm in ("hip", "knee"):
        m = re.search(rf"Gait {nm}: RMS error \| ([\d.]+) deg", out)
        if not m or float(m.group(1)) > 1.5:
            fails.append(f"t8: {nm} RMS {m.group(1) if m else '?'} > 1.5 deg")
    if "**Overall: PASS**" not in out:
        fails.append("t8: overall not PASS")
    b = make("reversed_knee", plan_t5, reverse_knee=True)
    out = run(b)
    if not re.search(r"T5 knee: direction .*\*\*FAIL\*\*", out):
        fails.append("t5: reversed knee not caught")
    if not re.search(r"T5 hip: direction .*\| PASS", out):
        fails.append("t5: hip direction should pass")
    print("SELFTEST " + ("PASS" if not fails else "FAIL: " + "; ".join(fails)))
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
