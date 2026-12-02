"""score_hold.py <prefix> ...  - score the ONE-LEG HOLD runs of run_one_leg_hold.ps1 (2026-12-01).

One line per run in results_physics/<prefix>_*: how long the robot stayed up with one foot off the floor, the pitch and
roll range in that time, the size of any 3 to 8 Hz swing of the pitch (the robot's standing knee swung at 5 Hz at full gain
on 2026-11-30), and the largest balance correction. HELD = on one foot for at least 5 s and upright at the end of the run.
The legs are not checked here (one foot is in the air and still); a run that goes on to walk is scored with score_seq.py.
"""
import glob
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))


def score(run):
    f = os.path.join(run, "motion.csv")
    if not os.path.exists(f):
        return None
    D = np.genfromtxt(f, delimiter=",", names=True)
    t = D["t_s"]
    dt = float(np.median(np.diff(t)))
    lo = np.minimum(D["loadL_BW"], D["loadR_BW"])
    tilt = np.maximum(np.abs(D["pitch_deg"]), np.abs(D["roll_deg"]))
    fell = np.flatnonzero(tilt > 35)
    t_fall = t[fell[0]] if len(fell) else np.nan
    one = (lo < 0.05) & (t > 4.0)
    if len(fell):
        one &= t < t_fall
    if not one.any():
        return dict(run=os.path.basename(run), held=False, t_one=0.0, t_fall=t_fall, p=(0, 0), r=(0, 0), osc=0.0, du=0.0, end=tilt[-1])
    i = np.flatnonzero(one)
    p = D["pitch_deg"][i]
    r = D["roll_deg"][i]
    # 3..8 Hz content of the pitch while on one foot (peak-to-peak of the band-passed signal, by FFT masking)
    osc = 0.0
    if len(p) > 64:
        P = np.fft.rfft(p - p.mean())
        fq = np.fft.rfftfreq(len(p), dt)
        P[(fq < 3) | (fq > 8)] = 0
        b = np.fft.irfft(P, len(p))
        osc = float(b.max() - b.min())
    du = max(np.abs(D[k][i]).max() for k in ("duLh", "duLk", "duRh", "duRk"))
    t_one = len(i) * dt
    held = t_one >= 5.0 and not len(fell) and tilt[t > t[-1] - 1.0].max() < 10
    return dict(run=os.path.basename(run), held=held, t_one=t_one, t_fall=t_fall, p=(p.min(), p.max()), r=(r.min(), r.max()), osc=osc, du=du, end=tilt[-1])


def main():
    rows = []
    for pfx in sys.argv[1:]:
        for run in sorted(glob.glob(os.path.join(HERE, "results_physics", pfx + "_*"))):
            if os.path.isdir(run):
                s = score(run)
                if s:
                    rows.append(s)
    print("%-34s %-5s %7s %8s %15s %15s %9s %7s" % ("run", "", "one leg", "fell at", "pitch range", "roll range", "3-8Hz p-p", "max du"))
    for s in rows:
        print("%-34s %-5s %6.1fs %8s %6.1f..%-7.1f %6.1f..%-7.1f %8.2f %7.1f" % (
            s["run"], "HELD" if s["held"] else "FELL", s["t_one"], "-" if np.isnan(s["t_fall"]) else "%.1f s" % s["t_fall"],
            s["p"][0], s["p"][1], s["r"][0], s["r"][1], s["osc"], s["du"]))
    if rows:
        print("held %d of %d" % (sum(s["held"] for s in rows), len(rows)))
    return rows


if __name__ == "__main__":
    main()
