"""score_stand.py <prefix> [more prefixes]  - score the standing tuning runs of run_tune_stand.ps1.

Reads results_physics/<prefix>_*/trace.csv (100 Hz) and physics_summary.txt and prints one line per run:
  how well it balances   peak pitch swing after the push, time to settle (inside +-1 deg of the final pitch for good),
                         rocking left in the last 1.5 s
  how the joints move    largest correction, fastest correction and fastest real joint speed after the push,
                         and the rms correction speed while standing still (gyro noise only)
Lower is better everywhere. The push comes at --push-t (default 5.0 s).
"""
import csv
import glob
import os
import statistics as st
import sys

T_PUSH = 5.0
JO = ("Lh", "Lk", "Rh", "Rk")


def score(folder):
    f = os.path.join(folder, "trace.csv")
    if not os.path.exists(f):
        return None
    r = list(csv.DictReader(open(f)))
    t = [float(x["t_s"]) for x in r]
    p = [float(x["pitch_deg"]) for x in r]
    du = [[float(x["du" + j]) for j in JO] for x in r]
    q = [[float(x["q" + j]) for j in JO] for x in r]
    summ = open(os.path.join(folder, "physics_summary.txt"), encoding="utf-8", errors="replace").read()
    fell = "FELL" in summ
    dt = 0.01
    dud = [[(b[k] - a[k]) / dt for k in range(4)] for a, b in zip(du, du[1:])]
    qd = [[(b[k] - a[k]) / dt for k in range(4)] for a, b in zip(q, q[1:])]
    i_p = next((i for i, a in enumerate(t) if a >= T_PUSH), len(t) - 1)
    quiet = [i for i, a in enumerate(t[:-1]) if 3.0 <= a < T_PUSH - 0.05]
    after = [i for i, a in enumerate(t[:-1]) if a >= T_PUSH]
    pre = [p[i] for i in quiet]
    p0 = st.mean(pre) if pre else 0.0
    out = {"fell": fell, "tend": t[-1], "stand": p0, "quiet_pp": (max(pre) - min(pre)) if pre else 0.0}
    out["noise_rms_dud"] = (sum(sum(v * v for v in dud[i]) / 4 for i in quiet) / max(1, len(quiet))) ** 0.5
    out["noise_rms_du"] = (sum(sum(v * v for v in du[i]) / 4 for i in quiet) / max(1, len(quiet))) ** 0.5
    if after and not fell:
        pa = [p[i] for i in after]
        pf = st.mean(pa[-100:])
        out["swing"] = max(abs(x - p0) for x in pa)
        late = [i for i in after if abs(p[i] - pf) > 1.0]
        out["settle"] = (t[late[-1]] - T_PUSH) if late else 0.0
        out["resid_pp"] = max(pa[-150:]) - min(pa[-150:])
        out["du_max"] = max(max(abs(v) for v in du[i]) for i in after)
        out["dud_max"] = max(max(abs(v) for v in dud[i]) for i in after)
        out["qd_max"] = max(max(abs(v) for v in qd[i]) for i in after)
        two = [i for i in after if t[i] < T_PUSH + 2.0]
        out["dud_rms"] = (sum(sum(v * v for v in dud[i]) / 4 for i in two) / max(1, len(two))) ** 0.5
    return out


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    rows = []
    for pre in sys.argv[1:]:
        for d in sorted(glob.glob(os.path.join(here, "results_physics", pre + "_*"))):
            if os.path.isdir(d):
                s = score(d)
                if s:
                    rows.append((os.path.basename(d), s))
    print(f"{'run':34s} {'result':9s} {'stand':>6s} {'swing':>6s} {'settle':>7s} {'left':>5s} | {'du max':>6s} {'du spd':>7s} {'jnt spd':>7s} {'rms spd':>7s} | {'noise du':>8s} {'noise spd':>9s}")
    print(f"{'':34s} {'':9s} {'deg':>6s} {'deg':>6s} {'s':>7s} {'deg':>5s} | {'deg':>6s} {'deg/s':>7s} {'deg/s':>7s} {'deg/s':>7s} | {'deg rms':>8s} {'deg/s rms':>9s}")
    for name, s in rows:
        if s["fell"] or "swing" not in s:
            print(f"{name:34s} {'FELL':9s} (ended at {s['tend']:.1f} s)")
            continue
        print(f"{name:34s} {'up':9s} {s['stand']:+6.1f} {s['swing']:6.1f} {s['settle']:7.2f} {s['resid_pp']:5.1f} | {s['du_max']:6.1f} {s['dud_max']:7.0f} {s['qd_max']:7.0f} {s['dud_rms']:7.1f} | {s['noise_rms_du']:8.3f} {s['noise_rms_dud']:9.2f}")


if __name__ == "__main__":
    main()
