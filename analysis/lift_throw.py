"""lift_throw.py <prefix> [more prefixes]  - what each lift does to the robot in the sim runs results_physics/<prefix>_*.

A lift = the moment one foot's load falls under 5 % of the weight while the other carries more than half.
For each run, over all its lifts:
  throw    largest backward change of the pitch during the lift move itself: from the start of the lift (the unloading
           moment minus the gait's lift time: 0.78 s, 1.5 s for "_L15_", 2.2 s for "_L22_") to 0.3 s after the foot is
           free [deg]. The window stops there because the carry then turns the chassis back on purpose (phiRun).
           The robot's recordings show 4 to 10.
  rear     smallest distance of the standing contact from the REAR end of its tab in the first 1 s on one foot [mm]
           (negative = off the tab)
  front    the same to the FRONT end
The tab is -22.9..18.7 mm, or -26.9..14.7 for runs with "_t4_" in the name (105-L / 111-B).
"""
import glob
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))


def lifts(run):
    f = os.path.join(run, "motion.csv")
    if not os.path.exists(f):
        return None
    d = np.genfromtxt(f, delimiter=",", names=True)
    t = d["t_s"]
    tab = (-26.9, 14.7) if "_t4_" in os.path.basename(run) else (-22.9, 18.7)
    name = os.path.basename(run)
    tl = 1.5 if "_L15_" in name else 2.2 if "_L22_" in name else 0.78
    out = []
    for arc, st, sw in (("arcL_mm", "loadL_BW", "loadR_BW"), ("arcR_mm", "loadR_BW", "loadL_BW")):
        one = (d[sw] < 0.05) & (d[st] > 0.5)
        starts = np.flatnonzero(one[1:] & ~one[:-1]) + 1
        for i in starts:
            if t[i] < 3.0:
                continue
            j = i
            while j < len(t) - 1 and one[j] and t[j] - t[i] < 1.0:
                j += 1
            if t[j] - t[i] < 0.3:      # a bounce, not a lift
                continue
            a = d[arc][i:j]
            a = a[np.isfinite(a)]
            if not len(a):
                continue
            w = (t >= t[i] - tl) & (t <= t[i] + 0.3)
            p = d["pitch_deg"][w]
            out.append((t[i], p[0] - p.min(), (a - tab[0]).min(), (tab[1] - a).min()))
    return out


def main():
    print("%-30s %5s %12s %12s %12s" % ("run", "lifts", "throw deg", "rear mm", "front mm"))
    for pfx in sys.argv[1:]:
        for run in sorted(glob.glob(os.path.join(HERE, "results_physics", pfx + "_*"))):
            if not os.path.isdir(run):
                continue
            L = lifts(run)
            if not L:
                print("%-30s %5s" % (os.path.basename(run), "none"))
                continue
            L = np.array(L)
            print("%-30s %5d %5.1f (max %4.1f) %5.1f (min %5.1f) %5.1f (min %5.1f)" % (
                os.path.basename(run), len(L), L[:, 1].mean(), L[:, 1].max(), L[:, 2].mean(), L[:, 2].min(), L[:, 3].mean(), L[:, 3].min()))


if __name__ == "__main__":
    main()
