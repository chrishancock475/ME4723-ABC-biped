"""score_seq.py <prefix> [more prefixes]  - score the step-sequence trials (physics_tipover_sim option fwSeq).

One line per run in results_physics/<prefix>_*: PASS / FAIL, steps done (from the console's "seq:" line), forward distance,
largest pitch and roll, worst margin of the standing contact to the nearer end of its tab while one foot carries the robot,
share of that time off the tab, end state. PASS = the sequence finished, the robot is upright in the last second
(|pitch| and |roll| < 10 deg, hip not dropped) and it moved forward at least 60 % of steps x step length.
Options: --tab lo,hi (tab ends along the sole in mm, default -22.9,18.7), --step mm (default 51), --csv file.
"""
import glob
import os
import re
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))


def score(run, tab=(-22.9, 18.7), step=51.0):
    f = os.path.join(run, "motion.csv")
    if not os.path.exists(f):
        return None
    d = np.genfromtxt(f, delimiter=",", names=True)
    t = d["t_s"]
    con = ""
    c = run + "_console.txt"
    if os.path.exists(c):
        con = open(c, "rb").read().replace(b"\0", b"").decode(errors="ignore")
    m = re.search(r"seq: (\d+) steps done at t = ([\d.]+)", con)
    steps, t_done = (int(m.group(1)), float(m.group(2))) if m else (0, float("nan"))
    last = t >= t[-1] - 1.0
    hy0 = np.median(d["hipY"][t < 0.4])
    up = (abs(d["pitch_deg"][last]).max() < 10 and abs(d["roll_deg"][last]).max() < 10 and d["hipY"][last].min() > 0.8 * hy0)
    dist = 1e3 * (d["hipZ"][-1] - d["hipZ"][0])
    ms = []
    for a, l, o in (("arcL_mm", "loadL_BW", "loadR_BW"), ("arcR_mm", "loadR_BW", "loadL_BW")):
        k = (d[o] < 0.05) & (d[l] > 0.5) & np.isfinite(d[a])
        ms.append(np.minimum(d[a][k] - tab[0], tab[1] - d[a][k]))
    mg = np.concatenate(ms) if ms else np.array([])
    need = 0.6 * steps * step
    ok = bool(m) and up and dist >= need and steps > 0
    fell = ""
    if not up:
        k = np.where((abs(d["pitch_deg"]) > 25) | (abs(d["roll_deg"]) > 25))[0]
        if len(k):
            i = k[0]
            fell = "fell %s at %.1f s" % ("forward" if d["pitch_deg"][i] > 15 else "backward" if d["pitch_deg"][i] < -15 else "sideways", t[i])
    return dict(run=os.path.basename(run), ok=ok, steps=steps, t_done=t_done, dist=dist, pitch=abs(d["pitch_deg"]).max(), roll=abs(d["roll_deg"]).max(),
                mg_min=mg.min() if len(mg) else float("nan"), off=100 * (mg < 0).mean() if len(mg) else float("nan"), fell=fell,
                speed=dist / t_done if m and t_done > 0 else float("nan"), end_t=t[-1])


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if "--model" in sys.argv:
        args.remove(sys.argv[sys.argv.index("--model") + 1])
    tab = (-22.9, 18.7)
    step = 51.0
    if "--tab" in sys.argv:
        tab = tuple(float(x) for x in sys.argv[sys.argv.index("--tab") + 1].split(","))
        args.remove(sys.argv[sys.argv.index("--tab") + 1])
    if "--step" in sys.argv:
        step = float(sys.argv[sys.argv.index("--step") + 1])
        args.remove(sys.argv[sys.argv.index("--step") + 1])
    rows = []
    for p in args:
        for run in sorted(glob.glob(os.path.join(HERE, "results_physics", p + "_*"))):
            if os.path.isdir(run):
                r = score(run, tab, step)
                if r:
                    rows.append(r)
    print("%-34s %-5s %5s %7s %6s %6s %8s %6s  %s" % ("run", "", "steps", "dist mm", "pitch", "roll", "margin", "off %", "end"))
    for r in rows:
        print("%-34s %-5s %5d %7.0f %6.1f %6.1f %8.1f %6.1f  %s" % (r["run"], "PASS" if r["ok"] else "FAIL", r["steps"], r["dist"], r["pitch"], r["roll"], r["mg_min"], r["off"],
                                                                 r["fell"] or ("done at %.1f s, %.1f mm/s" % (r["t_done"], r["speed"]) if r["steps"] else "sequence not finished")))
    n = len(rows)
    if n:
        print("passed %d of %d" % (sum(r["ok"] for r in rows), n))
    # Team rule (2026-12-01): no run counts as a pass until the legs are checked against each other (the sim lets them pass
    # through). Every PASS run goes through check_leg_contact.py here; --no-legs skips it, and then nothing printed is a pass.
    if n and "--no-legs" not in sys.argv:
        import subprocess
        import numpy as np
        model = sys.argv[sys.argv.index("--model") + 1] if "--model" in sys.argv else "model_revK"
        print("leg contact of the PASS runs (model %s): clear = never under 3 mm; touch = under 3 mm; through = 5 or more shared cells" % model)
        clear = 0
        for r in rows:
            if not r["ok"]:
                continue
            run = os.path.join(HERE, "results_physics", r["run"])
            subprocess.run([sys.executable, os.path.join(HERE, "check_leg_contact.py"), r["run"], "--model", model, "--every", "4"], capture_output=True)
            try:
                c = np.genfromtxt(os.path.join(run, "leg_contact.csv"), delimiter=",", names=True)
            except OSError:
                print("%-34s NOT CHECKED (check_leg_contact.py gave no result)" % r["run"])
                continue
            thr = 100 * np.mean(c["shared_cells"] >= 5)
            verdict = "through" if thr > 0 else ("touch" if c["gap_mm"].min() < 3 else "clear")
            clear += verdict == "clear"
            print("%-34s %-8s smallest gap %4.1f mm, through each other %3.0f %% of the run (up to %d cells)" % (r["run"], verdict, c["gap_mm"].min(), thr, c["shared_cells"].max()))
        print("passed AND legs clear: %d of %d" % (clear, n))
    elif n:
        print("legs NOT checked (--no-legs): none of these counts as a pass")
    return rows


if __name__ == "__main__":
    main()
