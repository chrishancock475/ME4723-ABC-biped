"""score_walk.py <prefix> [more prefixes] [--walk-t 3.0]  - score the walking runs of run_tune_walk.ps1.

Reads results_physics/<prefix>_*/motion.csv (100 Hz) and physics_summary.txt and prints one line per run:
  result      'walked' (stayed up to the end), or how far into the walk it fell and which way
  distance    how far the hip moved forward [mm], and how far sideways (drift)
  tilt        largest pitch and roll during the walk
  joints      fastest commanded correction and fastest real joint speed [deg/s]
  end         pitch rocking left in the last second (after the stop)
"""
import csv
import glob
import os
import sys

JO = ("Lh", "Lk", "Rh", "Rk")


def score(folder, t_walk):
    f = os.path.join(folder, "motion.csv")
    if not os.path.exists(f):
        return None
    r = list(csv.DictReader(open(f)))
    t = [float(x["t_s"]) for x in r]
    p = [float(x["pitch_deg"]) for x in r]
    rl = [float(x["roll_deg"]) for x in r]
    hz = [float(x["hipZ"]) for x in r]
    hx = [float(x["hipX"]) for x in r]
    hy = [float(x["hipY"]) for x in r]
    th = [[float(x["th" + j]) for j in JO] for x in r]
    du = [[float(x.get("du" + j, 0)) for j in JO] for x in r]
    summ = open(os.path.join(folder, "physics_summary.txt"), encoding="utf-8", errors="replace").read()
    fell = "FELL" in summ
    # the moment it is lost: tilt past the firmware's fall limits, or the hip dropping 30 mm
    i_w = next((i for i, a in enumerate(t) if a >= t_walk), 0)
    i_f = next((i for i in range(i_w, len(t)) if abs(p[i]) > 45 or abs(rl[i]) > 35 or hy[i] < hy[i_w] - 0.03), None)
    out = {"fell": fell or i_f is not None, "tend": t[-1]}
    i_e = i_f if i_f is not None else len(t) - 1
    if i_f is not None:
        out["t_fall"] = t[i_f] - t_walk
        out["dir"] = ("sideways " + ("L" if rl[i_f] > 0 else "R")) if abs(rl[i_f]) > abs(p[i_f]) * 0.8 else ("forward" if p[i_f] > 0 else "backward")
        out["at"] = "pitch %+.0f roll %+.0f" % (p[i_f], rl[i_f])
    elif fell:
        out["t_fall"] = t[-1] - t_walk
        out["dir"] = "?"
        out["at"] = "pitch %+.0f roll %+.0f" % (p[-1], rl[-1])
    w = range(i_w, max(i_w + 1, i_e - (30 if i_f is not None else 0)))      # the walk, without the last 0.3 s of a fall
    out["dist"] = 1000 * (hz[w[-1]] - hz[i_w])
    out["drift"] = 1000 * (hx[w[-1]] - hx[i_w])
    out["pmax"] = max(abs(p[i]) for i in w)
    out["rmax"] = max(abs(rl[i]) for i in w)
    dt = 0.01
    out["dud"] = max((abs(du[i + 1][k] - du[i][k]) / dt for i in w[:-1] for k in range(4)), default=0)
    out["qd"] = max((abs(th[i + 1][k] - th[i][k]) / dt * 57.2958 for i in w[:-1] for k in range(4)), default=0)
    out["du_max"] = max((abs(du[i][k]) for i in w for k in range(4)), default=0)
    tail = p[-100:]
    out["end_pp"] = max(tail) - min(tail)
    return out


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    t_walk = 3.0
    if "--walk-t" in sys.argv:
        t_walk = float(sys.argv[sys.argv.index("--walk-t") + 1])
        args = [a for a in args if a != sys.argv[sys.argv.index("--walk-t") + 1]]
    here = os.path.dirname(os.path.abspath(__file__))
    print(f"{'run':38s} {'result':34s} {'dist':>5s} {'drift':>6s} {'pitch':>6s} {'roll':>5s} | {'du max':>6s} {'du spd':>6s} {'jnt spd':>7s} | {'end p-p':>7s}")
    print(f"{'':38s} {'':34s} {'mm':>5s} {'mm':>6s} {'deg':>6s} {'deg':>5s} | {'deg':>6s} {'deg/s':>6s} {'deg/s':>7s} | {'deg':>7s}")
    for pre in args:
        for d in sorted(glob.glob(os.path.join(here, "results_physics", pre + "_*"))):
            if not os.path.isdir(d):
                continue
            s = score(d, t_walk)
            if not s:
                continue
            res = "walked and stopped" if not s["fell"] else "FELL %.1f s into the walk, %s" % (s["t_fall"], s["dir"])
            print(f"{os.path.basename(d):38s} {res:34s} {s['dist']:5.0f} {s['drift']:+6.0f} {s['pmax']:6.1f} {s['rmax']:5.1f} | {s['du_max']:6.1f} {s['dud']:6.0f} {s['qd']:7.0f} | {s['end_pp']:7.1f}")


if __name__ == "__main__":
    main()
