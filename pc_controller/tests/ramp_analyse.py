"""ramp_analyse.py <base>  - score a 1 deg/s ramp run (smv_run.ps1 -Test ramp).

For every 1 deg step (held 1 s) it takes the measured angle over the last 0.4 s of the hold (camera and servo have
settled by then), and reports per joint:
  slope / offset of measured vs commanded (linear fit), linearity (residual RMS and max),
  hysteresis (outbound vs return at the same command), step size (mean and spread of the measured 1 deg steps)
  and missed steps (a commanded 1 deg step that moved < 0.3 deg).
Writes <base>_ramp.md and <base>_ramp.png.
"""
import csv
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from track_joints import parse_log_line  # noqa: E402

base = Path(sys.argv[1].removesuffix(".mp4"))
cmds = []                                    # (pc_s, joint, deg)
for ln in open(str(base) + "_serial.log", encoding="utf-8-sig", errors="replace"):
    r = parse_log_line(ln)
    if r and r[1] == ">" and r[2].startswith("q "):
        p = r[2].split()
        if len(p) == 3:
            cmds.append((r[0] / 1000.0, int(p[1]), float(p[2])))
rows = [r for r in csv.DictReader(open(str(base) + "_angles.csv")) if r["ok"] == "1"]
t = np.array([float(r["unix_s"]) for r in rows])
meas = {"hip": np.array([float(r["hip_deg"]) for r in rows]), "knee": np.array([float(r["knee_deg"]) for r in rows])}

out, fig_data = [], {}
for name, jset in (("hip", (0, 2)), ("knee", (1, 3))):
    c = [x for x in cmds if x[1] in jset]
    # the ramp joint is the one with the most commands in this group
    j = max(jset, key=lambda jj: sum(1 for x in c if x[1] == jj))
    c = [x for x in c if x[1] == j]
    pts = []
    for (t0, _, q), nxt in zip(c, c[1:] + [(c[-1][0] + 1.0, j, None)]):
        hold = min(nxt[0] - t0, 1.5)
        if hold < 0.7:
            continue
        m = (t >= t0 + hold - 0.4) & (t < t0 + hold)
        if m.sum() >= 1:
            pts.append((q, float(np.median(meas[name][m])), t0))
    if len(pts) < 5:
        out.append(f"| {name} | not enough samples ({len(pts)}) | | |")
        continue
    P = np.array(pts)
    q, y = P[:, 0], P[:, 1]
    a, b = np.polyfit(q, y, 1)
    res = y - (a * q + b)
    # hysteresis: same command visited going out and coming back (direction of travel from the previous command)
    d = np.sign(np.diff(q, prepend=q[0]))
    hy = []
    for v in np.unique(q):
        up, dn = y[(q == v) & (d > 0)], y[(q == v) & (d < 0)]
        if len(up) and len(dn):
            hy.append(abs(up.mean() - dn.mean()))
    steps = np.diff(y)[np.abs(np.diff(q)) == 1] * np.sign(np.diff(q)[np.abs(np.diff(q)) == 1])
    missed = int((steps < 0.3).sum())
    fig_data[name] = (q, y, a, b, res, j)
    out += [f"| {name} (q {j}) | slope (measured / commanded) | {a:.3f} | 0.9 - 1.1 | {'PASS' if 0.9 <= a <= 1.1 else '**FAIL**'} |",
            f"| {name} | offset at 0 | {b:+.2f} deg | info | info |",
            f"| {name} | linearity: residual RMS / max | {res.std():.2f} / {abs(res).max():.2f} deg | max < 2 deg | {'PASS' if abs(res).max() < 2 else '**FAIL**'} |",
            f"| {name} | hysteresis (out vs back, mean / max) | {np.mean(hy) if hy else float('nan'):.2f} / {max(hy) if hy else float('nan'):.2f} deg | max < 2 deg | {'PASS' if hy and max(hy) < 2 else '**FAIL**'} |",
            f"| {name} | 1 deg steps: mean / spread | {steps.mean():.2f} / {steps.std():.2f} deg | mean 0.8 - 1.2 | {'PASS' if 0.8 <= steps.mean() <= 1.2 else '**FAIL**'} |",
            f"| {name} | missed steps (< 0.3 deg) | {missed} of {len(steps)} | info | info |"]

md = [f"# Ramp 1 deg/s: {base.name}", "", "| Joint | Metric | Value | Limit | Result |", "|---|---|---|---|---|"] + out
overall = "FAIL" if any("FAIL" in r for r in out) else "PASS"
md += ["", f"**Overall: {overall}**"]
Path(str(base) + "_ramp.md").write_text("\n".join(md) + "\n", encoding="utf-8")
print("\n".join(md))

try:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    fig, ax = plt.subplots(2, len(fig_data), figsize=(6 * len(fig_data), 7), squeeze=False)
    for i, (name, (q, y, a, b, res, j)) in enumerate(fig_data.items()):
        ax[0, i].plot(q, y, ".-", lw=0.8, ms=4, label="measured")
        ax[0, i].plot(q, q, "k--", lw=0.8, label="1:1")
        ax[0, i].set_title(f"{name} (q {j}): slope {a:.3f}")
        ax[0, i].set_xlabel("commanded [deg]"); ax[0, i].set_ylabel("measured [deg]"); ax[0, i].legend(); ax[0, i].grid(alpha=0.3)
        ax[1, i].plot(np.arange(len(res)), res, ".-", lw=0.8, ms=4)
        ax[1, i].axhline(0, color="k", lw=0.6)
        ax[1, i].set_xlabel("step number (time order)"); ax[1, i].set_ylabel("residual from the fit [deg]"); ax[1, i].grid(alpha=0.3)
    fig.suptitle(f"{base.name}: {overall}")
    fig.tight_layout()
    fig.savefig(str(base) + "_ramp.png", dpi=110)
    print("plot: " + str(base) + "_ramp.png")
except Exception as e:  # noqa: BLE001
    print("no plot: " + str(e))
