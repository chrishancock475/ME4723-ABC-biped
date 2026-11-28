"""check_servo_torque.py <run folder> [--plot]  - how large and how long are the servo torque peaks in a simulated walk?

The physics simulation (physics_tipover_sim.m) moves the joints as position servos and does not limit their torque. Its
summary prints only the largest torque "the motion needed" (inverse dynamics on the logged motion, 5 ms smoothing) next
to an allowable 0.12 N m. This reads the whole torque history (results_physics/<run>/torque.csv, written by the
'startstop' mode from 2026-11-28) and says whether a peak is a spike of a few ms or a load the servo has to hold.

Limits used (analysis/biped_rocker_analysis.m, the servo rating used in the analysis: 2.8 kg cm stall):
  stall      0.275 N m   the servo cannot give more: above this the real joint falls behind its command
  allowable  0.120 N m   stall / 2.28, the design figure of the sizing analysis
Output per joint: the peak, the peak of the 20 / 50 / 100 ms average, the rms and the mean size over the walk, the share
of the walk above each limit and the longest unbroken stretch above it; then the largest excursions above the allowable
with what the feet were doing (time since the last touchdown, load on each foot).
"""
import argparse
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
STALL = 2.8 * 9.80665 / 100          # 2.8 kg cm in N m
ALLOW = STALL / 2.28
JOINTS = [("tqLh", "hip L"), ("tqRh", "hip R"), ("tqLk", "knee L"), ("tqRk", "knee R")]


def runs_above(mask, t):
    """list of (start, end) times of the unbroken stretches where mask is true"""
    d = np.diff(np.r_[0, mask.astype(int), 0])
    a, b = np.flatnonzero(d == 1), np.flatnonzero(d == -1) - 1
    return [(t[i], t[j]) for i, j in zip(a, b)]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("run")
    ap.add_argument("--plot", action="store_true")
    ap.add_argument("--t0", type=float, default=4.0, help="start of the walk in the tuning runs [s]")
    a = ap.parse_args()
    run = Path(a.run)
    if not run.is_absolute():
        run = HERE / "results_physics" / a.run
    T = np.genfromtxt(run / "torque.csv", delimiter=",", names=True)
    M = np.genfromtxt(run / "motion.csv", delimiter=",", names=True)
    t = T["t_s"]
    dt = float(np.median(np.diff(t)))
    w = t > a.t0
    avg = lambda x, s: np.convolve(x, np.ones(max(1, round(s / dt))) / max(1, round(s / dt)), mode="same")  # noqa: E731
    # touchdowns: a foot's load rises through 5 % of the weight
    td = []
    for col in ("loadL_BW", "loadR_BW"):
        ld = M[col]
        td += list(M["t_s"][1:][(ld[:-1] < 0.05) & (ld[1:] >= 0.05)])
    td = np.sort(np.array(td))
    print(f"run {run.name}: torque at {1/dt:.0f} Hz, walk from {a.t0:g} s to {t[-1]:.1f} s; allowable {ALLOW:.3f}, stall {STALL:.3f} N m")
    print("joint    peak   20 ms  50 ms  100 ms   rms    mean |  above allowable: share, longest |  above stall: share, longest, count")
    exc = []
    for col, name in JOINTS:
        x = np.abs(T[col])
        xw = x[w]
        row = [xw.max()] + [np.abs(avg(T[col], s))[w].max() for s in (0.02, 0.05, 0.10)] + [np.sqrt((xw ** 2).mean()), xw.mean()]
        ra = runs_above(x[w] > ALLOW, t[w])
        rs = runs_above(x[w] > STALL, t[w])
        la = max((e - s + dt for s, e in ra), default=0.0)
        ls = max((e - s + dt for s, e in rs), default=0.0)
        print(f"{name:7s} " + " ".join(f"{v:6.3f}" for v in row)
              + f" |  {100*np.mean(xw > ALLOW):5.1f} %  {1e3*la:6.0f} ms |  {100*np.mean(xw > STALL):5.2f} %  {1e3*ls:5.0f} ms  {len(rs)}")
        for s, e in ra:
            m = (t >= s) & (t <= e)
            exc.append((x[m].max(), s, e - s + dt, name))
    exc.sort(reverse=True)
    print("largest stretches above the allowable (peak N m, start s, length ms, joint; s after the last touchdown; load L / R in body weights):")
    for pk, s, ln, name in exc[:8]:
        k = np.searchsorted(M["t_s"], s)
        k = min(k, len(M) - 1)
        last = td[td <= s + 0.02]
        since = f"{s - last[-1]:5.2f}" if last.size else "  -  "
        print(f"  {pk:5.3f}  {s:7.2f}  {1e3*ln:5.0f}  {name:7s}  {since}  {M['loadL_BW'][k]:4.2f} / {M['loadR_BW'][k]:4.2f}")
    if a.plot:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        fig, ax = plt.subplots(2, 1, figsize=(15, 7), sharex=True)
        for col, name in JOINTS:
            ax[0].plot(t, T[col], lw=0.6, label=name)
            ax[1].plot(t, avg(T[col], 0.05), lw=0.8, label=name)
        for axx, ttl in zip(ax, ("servo torque the motion needed [N m] (5 ms smoothing)", "the same, 50 ms average")):
            for lim, c in ((ALLOW, "tab:orange"), (STALL, "r")):
                axx.axhline(lim, color=c, ls="--", lw=0.8); axx.axhline(-lim, color=c, ls="--", lw=0.8)
            for x0 in td:
                axx.axvline(x0, color="0.8", lw=0.6, zorder=0)
            axx.set_title(ttl + "; orange: allowable, red: stall, grey: a foot touches down"); axx.set_ylim(-0.4, 0.4)
        ax[0].legend(ncol=4, loc="upper right"); ax[1].set_xlabel("time [s]")
        fig.tight_layout(); fig.savefig(run / "servo_torque.png", dpi=110)
        print("plot:", run / "servo_torque.png")
    return 0


if __name__ == "__main__":
    sys.exit(main())
