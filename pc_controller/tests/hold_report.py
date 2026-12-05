"""hold_report.py - one-leg holds from the flight recorder, side by side (2026-12-04, plan phase 0).

    python hold_report.py <recorder csv> [<recorder csv> ...] [--out report.md]

Takes the recorder files of holds (first_walk.py ..._bb.csv, or recorder.csv in a Walk sequence run folder; the same
columns) and reports for each the part where one foot is in the air:
  stance leg (the leg whose knee is not folded), samples, pitch mean and range, roll mean, the stance knee and hip
  correction ranges, the pitch-rate RMS, the main frequency of the stance knee correction and how its swing grows
  (peak-to-peak per 0.5 s), and the front foot's contact by the plain formula s = -3.49 x (hip q + knee q - pitch).
A hold with a growing swing at 5 to 8 Hz is the balance loop oscillating (2026-12-04 09:45: 7.4 Hz, 3 -> 12 deg).
"""
import argparse
import csv
import math

import numpy as np


def hold(path):
    R = list(csv.DictReader(open(path)))
    g = lambda n: np.array([float(r[n]) for r in R])
    t, p, ro, rate = g("t_s"), g("pitch_deg"), g("roll_deg"), g("rate_dps")
    q = {k: g(k) for k in ("qLh", "qLk", "qRh", "qRk")}
    du = {k: g(k) for k in ("duLh", "duLk", "duRh", "duRk")}
    run = np.array([r["state"] == "RUN" for r in R])
    lk, rk = q["qLk"], q["qRk"]
    single = run & (np.minimum(lk, rk) < -30)               # one knee folded = that foot in the air
    if single.sum() < 20:
        return {"file": path, "note": f"no one-foot part found ({single.sum()} samples)"}
    side = "R" if np.median(lk[single]) < np.median(rk[single]) else "L"   # the folded knee is the lifted leg
    S = "R" if side == "R" else "L"
    m = single
    k, h = du["du" + S + "k"][m], du["du" + S + "h"][m]
    tt = t[m]; dt = float(np.median(np.diff(tt))) if len(tt) > 2 else 0.01
    kk = k - k.mean()
    F = np.abs(np.fft.rfft(kk * np.hanning(len(kk)))); fr = np.fft.rfftfreq(len(kk), dt)
    band = fr > 1.0
    f0 = float(fr[band][F[band].argmax()]) if band.any() else math.nan
    n = max(1, int(round(0.5 / dt)))
    pp = [float(k[i:i + n].max() - k[i:i + n].min()) for i in range(0, len(k) - n + 1, n)]
    c = -3.49 * (q["q" + S + "h"][m] + q["q" + S + "k"][m] - p[m])
    return {"file": path, "stance": "right" if side == "R" else "left", "n": int(m.sum()), "secs": float(tt[-1] - tt[0]),
            "pitch": (float(p[m].mean()), float(p[m].min()), float(p[m].max())), "roll": float(ro[m].mean()),
            "knee": (float(k.min()), float(k.max())), "hip": (float(h.min()), float(h.max())),
            "rate_rms": float(np.sqrt(np.mean(rate[m] ** 2))), "f0": f0, "pp": pp,
            "contact": (float(c.mean()), float(c.min()), float(c.max())),
            "grows": len(pp) >= 3 and pp[-1] > 2 * pp[0] and pp[-1] > 4}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("files", nargs="+")
    ap.add_argument("--out")
    a = ap.parse_args()
    out = ["| Recording | Stance | One-foot s | Pitch mean (range) [deg] | Roll mean [deg] | Stance knee corr. [deg] | "
           "Stance hip corr. [deg] | Rate RMS [deg/s] | Main freq. [Hz] | Knee swing per 0.5 s [deg] | Contact mean (range) [mm] |",
           "|---|---|---|---|---|---|---|---|---|---|---|"]
    for f in a.files:
        r = hold(f)
        name = f.replace("\\", "/").split("/")[-1] if not f.endswith("recorder.csv") else f.replace("\\", "/").split("/")[-2]
        if "note" in r:
            out.append(f"| {name} | {r['note']} |||||||||"); continue
        grow = " (GROWS)" if r["grows"] else ""
        out.append(f"| {name} | {r['stance']} | {r['secs']:.2f} | {r['pitch'][0]:+.1f} ({r['pitch'][1]:+.1f} to {r['pitch'][2]:+.1f}) | "
                   f"{r['roll']:+.1f} | {r['knee'][0]:+.1f} to {r['knee'][1]:+.1f} | {r['hip'][0]:+.1f} to {r['hip'][1]:+.1f} | "
                   f"{r['rate_rms']:.0f} | {r['f0']:.1f} | {' '.join(f'{v:.1f}' for v in r['pp'])}{grow} | "
                   f"{r['contact'][0]:+.1f} ({r['contact'][1]:+.1f} to {r['contact'][2]:+.1f}) |")
    print("\n".join(out))
    if a.out:
        open(a.out, "w", encoding="utf-8").write("\n".join(out) + "\n")
        print("written", a.out)


if __name__ == "__main__":
    main()
