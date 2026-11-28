"""check_leg_contact.py <run folder> [--model model_asbuilt] [--plot]  - do the two legs touch in a simulated walk?

The physics simulation (physics_tipover_sim.m) lets the legs pass through each other. Its own "side clearance" line looks
at the planned joint angles only, with rigid hips. This check takes the motion the simulation actually produced
(results_physics/<run>/motion.csv: joint angles and the sideways give of each leg at its hip, 100 Hz), puts the surface
points of both legs (results_physics/<model>/leg_samples.mat, from physics_tipover_sim('modelout', ...)) in the torso
frame and finds the smallest distance between the left and the right leg at every sample.

The surface points are 3 mm apart, so a printed distance can be up to about 2 mm more than the true gap: read anything
under 3 mm as contact. Two legs that pass THROUGH each other are counted separately: the number of 2 mm cells that hold
surface points of both legs ("shared cells"; 0 when the legs are apart, a few when they only touch, tens when one is
inside the other).

Output: the smallest gap over the run, when and between which parts; how much of the walk has shared cells, with one
foot off the floor and with both feet loaded; the closest moment in every 2 s. --plot saves
<run>/leg_contact.png (gap against time and the two feet at the worst moment, front and side view).
"""
import argparse
import sys
from pathlib import Path

import numpy as np
import scipy.io as sio
from scipy.spatial import cKDTree

HERE = Path(__file__).resolve().parent


def rot_x(a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def rot_z(a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def place(M, leg, th_h, th_k, rho):
    """thigh and shin/foot points of one leg (0 left, 1 right) in the torso frame, 3xN each"""
    K = M["K"].reshape(3, 1)
    th = rot_x(th_h) @ M["S%d" % (2 + leg)]
    sh = rot_x(th_h) @ K + rot_x(th_h + th_k) @ (M["S%d" % (4 + leg)] - K)
    h = np.array([[float(M["hipX"].ravel()[leg])], [0.0], [0.0]])
    Rz = rot_z(rho)
    return h + Rz @ (th - h), h + Rz @ (sh - h)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("run")
    ap.add_argument("--model", default="model_asbuilt")
    ap.add_argument("--plot", action="store_true")
    ap.add_argument("--every", type=int, default=2, help="use every n-th sample of motion.csv (100 Hz)")
    ap.add_argument("--rigid", action="store_true", help="ignore the sideways give (rho = 0): the planned geometry")
    a = ap.parse_args()
    run = Path(a.run)
    if not run.is_absolute():
        run = HERE / "results_physics" / a.run
    M = sio.loadmat(HERE / "results_physics" / a.model / "leg_samples.mat")
    D = np.genfromtxt(run / "motion.csv", delimiter=",", names=True)
    idx = np.arange(0, len(D), a.every)
    names = ["thigh L", "shin/foot L", "thigh R", "shin/foot R"]
    gap = np.full(len(idx), np.inf)
    shared = np.zeros(len(idx), int)
    who = np.zeros((len(idx), 2), int)
    pts = [None] * len(idx)
    for n, i in enumerate(idx):
        r = D[i]
        rl, rr = (0.0, 0.0) if a.rigid else (r["rhoL"], r["rhoR"])
        L = place(M, 0, r["thLh"], r["thLk"], rl)
        R = place(M, 1, r["thRh"], r["thRk"], rr)
        cl = set(map(tuple, np.round(np.hstack(L).T / 0.002).astype(int)))
        shared[n] = len(cl & set(map(tuple, np.round(np.hstack(R).T / 0.002).astype(int))))
        for bi, PL in enumerate(L):
            tree = cKDTree(PL.T)
            for bj, PR in enumerate(R):
                d, j = tree.query(PR.T)
                k = d.argmin()
                if d[k] < gap[n]:
                    gap[n] = d[k]
                    who[n] = (bi, 2 + bj)
                    pts[n] = (PL[:, j[k]], PR[:, k])
    t = D["t_s"][idx]
    g = gap * 1e3
    k = g.argmin()
    print(f"run {run.name}: {len(idx)} samples, {t[0]:.1f}..{t[-1]:.1f} s" + ("  (sideways give ignored)" if a.rigid else ""))
    print(f"smallest gap between the legs: {g[k]:.1f} mm at t = {t[k]:.2f} s, {names[who[k, 0]]} to {names[who[k, 1]]}")
    pl, pr = pts[k]
    print("  left point  (x sideways, y up, z forward, from the hip axis) [mm]: %.1f, %.1f, %.1f" % tuple(1e3 * pl))
    print("  right point [mm]: %.1f, %.1f, %.1f" % tuple(1e3 * pr))
    print("  sideways give then: left %.1f deg, right %.1f deg" % (np.rad2deg(D["rhoL"][idx[k]]), np.rad2deg(D["rhoR"][idx[k]])))
    for lim in (3, 5, 8):
        print(f"  share of the run with a gap under {lim} mm: {100 * np.mean(g < lim):.1f} %")
    if "loadL_BW" in D.dtype.names:
        lo = np.minimum(D["loadL_BW"][idx], D["loadR_BW"][idx])
        mv = t > 4.0                                    # the walk starts at 3 s in the tuning runs
        for lab, m in (("one foot off the floor", mv & (lo < 0.05)), ("both feet loaded", mv & (lo >= 0.05))):
            if m.any():
                print(f"  legs through each other (5 or more shared cells), {lab}: {100 * np.mean(shared[m] >= 5):.0f} % of that time, "
                      f"up to {shared[m].max()} cells")
    # the closest moments, one per second
    print("closest moment in each 2 s of the run [mm]:")
    line = []
    for t0 in np.arange(t[0], t[-1], 2.0):
        m = (t >= t0) & (t < t0 + 2.0)
        if m.any():
            j = np.flatnonzero(m)[g[m].argmin()]
            line.append(f"{t[j]:6.2f} s {g[j]:5.1f} ({names[who[j, 0]][:5].strip()[0:1]}{'T' if who[j, 0] == 0 else 'F'}-{'T' if who[j, 1] == 2 else 'F'})")
    for i in range(0, len(line), 4):
        print("   " + "   ".join(line[i:i + 4]))
    print("   (T = thigh, F = shin/foot; left part first)")
    if a.plot:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        fig, ax = plt.subplots(1, 3, figsize=(15, 4.6))
        ax[0].plot(t, g, lw=0.8)
        ax[0].axhline(3, color="r", lw=0.8, ls="--")
        ax[0].set_xlabel("time [s]"); ax[0].set_ylabel("smallest gap between the legs [mm]"); ax[0].set_ylim(0, max(30, g.max() * 0.2))
        ax[0].set_title("gap between the legs (under 3 mm = contact)")
        r = D[idx[k]]
        L = place(M, 0, r["thLh"], r["thLk"], r["rhoL"])[1] * 1e3
        R = place(M, 1, r["thRh"], r["thRk"], r["rhoR"])[1] * 1e3
        for axx, (u, v, lab) in zip(ax[1:], [(0, 1, "front view: x sideways"), (2, 1, "side view: z forward")]):
            axx.plot(L[u], L[v], ".", ms=1.5, color="tab:blue", label="left shin/foot")
            axx.plot(R[u], R[v], ".", ms=1.5, color="tab:orange", label="right shin/foot")
            axx.plot([1e3 * pl[u], 1e3 * pr[u]], [1e3 * pl[v], 1e3 * pr[v]], "r-o", ms=4)
            axx.set_aspect("equal"); axx.set_ylim(-215, -120); axx.set_title(f"{lab}, t = {t[k]:.2f} s"); axx.set_xlabel("[mm]")
        ax[1].legend(markerscale=6, loc="upper center")
        fig.tight_layout(); fig.savefig(run / "leg_contact.png", dpi=110)
        print("plot:", run / "leg_contact.png")
    np.savetxt(run / "leg_contact.csv", np.c_[t, g, shared], delimiter=",", header="t_s,gap_mm,shared_cells", comments="", fmt="%.3f")
    return 0


if __name__ == "__main__":
    sys.exit(main())
