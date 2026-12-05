"""servo_compare.py - step response of each joint from smv_ble.py probe runs, one leg against the other (2026-12-04).

    python servo_compare.py <probe base for the left leg> <probe base for the right leg> [--out report.md]

A probe run (smv_ble.py probe --leg L|R --forward left|right) moves each joint 10 deg and back, 2 s each, while the
webcam tracks the markers on the leg in view; track_joints.py analyse writes <base>_angles.csv. The camera sees ONE leg,
so record the probe once per leg (camera on that leg's side) and give both bases here.

For every move of the two joints of the leg in view it reports, from the measured angle against the time the command
was sent (the "# PROBE" notes of <base>_serial.log):
  delay    time until 10 % of the measured change      rise      10 % to 90 %
  overshoot  beyond the final change, % of it            change    measured change for a 10 deg command
  play     difference between where the joint settled going out and coming back to the same command [deg]
Plan: docs/PLAN_continuous_walking.html, phase 0. The camera runs at about 30 frames a second, so times are +-0.033 s.
"""
import argparse
import csv
import math
import sys

import numpy as np

JN = {0: "left hip", 1: "left knee", 2: "right hip", 3: "right knee"}


def load(base):
    A = [r for r in csv.DictReader(open(base + "_angles.csv")) if r.get("ok", "1") == "1"]
    t = np.array([float(r["unix_s"]) for r in A])
    ang = {"hip": np.array([float(r["hip_deg"]) for r in A]), "knee": np.array([float(r["knee_deg"]) for r in A])}
    notes = []
    for ln in open(base + "_serial.log", encoding="utf-8", errors="replace"):
        if " # PROBE" in ln:
            notes.append((int(ln.split(" ", 2)[0]) / 1000.0, ln.split("# PROBE", 1)[1].strip()))
    return t, ang, notes


def response(t, y, t_cmd, t_end):
    """step response of y after a command at t_cmd, until t_end"""
    pre = (t > t_cmd - 0.5) & (t <= t_cmd)
    post = (t > t_cmd) & (t < t_end)
    if pre.sum() < 3 or post.sum() < 8:
        return None
    y0 = float(np.median(y[pre]))
    tt, yy = t[post] - t_cmd, y[post] - y0
    tail = tt > tt[-1] - 0.5
    fin = float(np.median(yy[tail]))
    if abs(fin) < 1.0:
        return {"change": fin, "delay": math.nan, "rise": math.nan, "over": math.nan, "end": y0 + fin, "start": y0}
    s = np.sign(fin); z = yy * s / abs(fin)                       # 0 -> 1 normalised
    def first(level):
        i = np.argmax(z >= level)
        return float(tt[i]) if z[i] >= level else math.nan
    t10, t90 = first(0.1), first(0.9)
    return {"change": fin, "delay": t10, "rise": t90 - t10, "over": max(0.0, (float(z.max()) - 1.0) * 100.0),
            "end": y0 + fin, "start": y0}


def report(base, label):
    t, ang, notes = load(base)
    rows = []
    for k, (tc, what) in enumerate(notes):
        t_end = notes[k + 1][0] if k + 1 < len(notes) else tc + 2.0
        parts = what.split()
        if not parts or not parts[0].startswith("q") and parts[0] != "back":
            continue
        j = int(parts[1][1:]) if parts[0] == "back" else int(parts[0][1:])
        if j not in JN:
            continue
        key = "hip" if j in (0, 2) else "knee"
        r = response(t, ang[key], tc, t_end)
        if r and abs(r["change"]) >= 1.0:          # under 1 deg: a joint of the other leg (the camera sees one leg)
            r.update(joint=JN[j], move="back" if parts[0] == "back" else "out", label=label)
            rows.append(r)
    # play: settled angle before the move out minus settled angle after coming back
    for a, b in zip(rows[0::2], rows[1::2]):
        if a["joint"] == b["joint"]:
            b["play"] = b["end"] - a["start"]
    return rows


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("bases", nargs="+", help="probe bases (pc_controller/tests/logs_cam/smv_..., without _angles.csv)")
    ap.add_argument("--out", help="also write the table to this Markdown file")
    a = ap.parse_args()
    out = ["| Run | Joint | Move | Change [deg] | Delay [s] | Rise 10-90 % [s] | Overshoot [%] | Play [deg] |",
           "|---|---|---|---|---|---|---|---|"]
    f = lambda v, n=2: "-" if v is None or (isinstance(v, float) and math.isnan(v)) else f"{v:.{n}f}"
    for b in a.bases:
        try:
            rows = report(b, b.replace("\\", "/").split("/")[-1])
        except FileNotFoundError as e:
            print(f"{b}: {e}", file=sys.stderr); continue
        if not rows:
            print(f"{b}: no probe moves found (no '# PROBE' notes or no tracked angles)", file=sys.stderr)
        for r in rows:
            out.append(f"| {r['label']} | {r['joint']} | {r['move']} | {f(r['change'], 1)} | {f(r['delay'])} | {f(r['rise'])} | "
                       f"{f(r['over'], 0)} | {f(r.get('play'), 1)} |")
    print("\n".join(out))
    if a.out:
        open(a.out, "w", encoding="utf-8").write("\n".join(out) + "\n")
        print("written", a.out)


if __name__ == "__main__":
    main()
