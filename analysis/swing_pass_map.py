"""swing_pass_map.py [--model model_asbuilt] [--plot]  - can the swing foot get past the standing leg at all?

A question of shape only, with no dynamics and no gait: the robot stands on one leg and leans sideways toward the
lifted leg by a given angle (the sideways give of the standing hip; measured 7.5 deg on the robot, 2026-11-26). The
swing leg has two joints, hip and knee. For every pair of swing angles on a grid this finds the gap between the swing
shin/foot (with its inward tab) and everything it could hit: the standing leg, the battery with its bracket, the chassis
bottom, the floor. Then it asks for the best route through those poses from "swing foot behind the standing foot" to
"swing foot ahead of it" and prints the smallest gap on that route (the widest way through). A route with a gap of
about 0 means no gait can step past without the legs touching, however it is timed.

Geometry: surface points of the legs from physics_tipover_sim('modelout', ...) (results_physics/<model>/leg_samples.mat,
3 mm apart: a printed gap can be up to about 2 mm more than the true one). Frame: hip axis at the origin, x sideways
(left leg at +x), y up, z forward. The left leg stands; the right leg swings.
"""
import argparse
import heapq
from pathlib import Path

import numpy as np
import scipy.io as sio
from scipy.spatial import cKDTree

import check_leg_contact as clc

HERE = Path(__file__).resolve().parent
TH_CAD = np.array([-0.027693, 0.019293])          # th = TH_CAD - q  (hip, knee), gait_tables*.h
# torso parts between the legs, hip-axis frame [m] (model report of physics_tipover_sim): battery box, and the same
# footprint up to the chassis for its drop bracket; chassis from its bottom up
BOXES = [((-0.0105, 0.0105), (-0.0799, -0.0281), (-0.0339, 0.0341)),
         ((-0.0460, 0.0460), (-0.0401, 0.0600), (-0.0309, 0.0311))]


def box_gap(P, box):
    d = np.zeros(P.shape[1])
    out = np.zeros_like(P)
    for a in range(3):
        lo, hi = box[a]
        out[a] = np.maximum(np.maximum(lo - P[a], P[a] - hi), 0)
    d = np.sqrt((out ** 2).sum(0))
    return d.min()


def one_lean(M, lean, q_st, qh, qk):
    """gap [m] for every swing pose (hip x knee), the foot height over the floor and how far ahead the swing foot is"""
    hL = np.array([[float(M["hipX"].ravel()[0])], [0.0], [0.0]])
    Rw = clc.rot_z(lean)                                             # torso frame -> world (standing leg upright)
    world = lambda P: hL + Rw @ (P - hL)                             # noqa: E731
    th_s = TH_CAD - np.deg2rad(q_st)
    st = [world(p) for p in clc.place(M, 0, th_s[0], th_s[1], -lean)]
    stance = np.hstack(st)
    tree = cKDTree(stance.T)
    floor = st[1][1].min()
    low = st[1][:, st[1][1] < floor + 0.004]
    z_st = low[2].mean()
    gap = np.zeros((len(qh), len(qk)))
    lift = np.zeros_like(gap)
    ahead = np.zeros_like(gap)
    S5 = M["S5"]
    sole = S5[:, S5[1] < S5[1].min() + 0.004]                         # the swing foot's sole, CAD pose
    mark = np.array([[sole[0].mean()], [sole[1].min()], [sole[2].mean()]])
    K = M["K"].reshape(3, 1)
    hR = np.array([[float(M["hipX"].ravel()[1])], [0.0], [0.0]])
    for i, a in enumerate(qh):
        for j, b in enumerate(qk):
            th = TH_CAD - np.deg2rad([a, b])
            sh_t = clc.place(M, 1, th[0], th[1], 0.0)[1]              # swing shin/foot, torso frame
            sh = world(sh_t)
            g = tree.query(sh.T)[0].min()
            for bx in BOXES:
                g = min(g, box_gap(sh_t, bx))
            lift[i, j] = sh[1].min() - floor
            m = clc.rot_x(th[0]) @ K + clc.rot_x(th[0] + th[1]) @ (mark - K)
            ahead[i, j] = float(world(m)[2, 0]) - z_st
            gap[i, j] = g if lift[i, j] > -0.001 else -1.0            # below the floor: not a pose
    return gap, lift, ahead


def widest(gap, start, goal):
    """largest g such that poses with gap >= g connect start to goal (8 neighbours); -1 if none"""
    best = np.full(gap.shape, -np.inf)
    pq = []
    for i, j in zip(*np.nonzero(start)):
        best[i, j] = gap[i, j]
        heapq.heappush(pq, (-gap[i, j], i, j))
    while pq:
        w, i, j = heapq.heappop(pq)
        w = -w
        if w < best[i, j]:
            continue
        if goal[i, j]:
            return w
        for di in (-1, 0, 1):
            for dj in (-1, 0, 1):
                a, b = i + di, j + dj
                if (di or dj) and 0 <= a < gap.shape[0] and 0 <= b < gap.shape[1]:
                    v = min(w, gap[a, b])
                    if v > best[a, b]:
                        best[a, b] = v
                        heapq.heappush(pq, (-v, a, b))
    return -1.0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", default="model_asbuilt")
    ap.add_argument("--step", type=float, default=3.0, help="grid step of the swing angles [deg]")
    ap.add_argument("--apart", type=float, default=40.0, help="behind / ahead = the swing foot this far from the standing foot [mm]")
    ap.add_argument("--plot", action="store_true")
    ap.add_argument("--knee-min", type=float, default=-85.5, help="deepest knee fold [deg]: -85.5 as the horns are fitted, -110 = the firmware limit")
    ap.add_argument("--leans", type=float, nargs="+", default=[0, 1, 2, 3, 4, 5, 6, 7.5])
    ap.add_argument("--quick", action="store_true", help="one standing-leg pose only")
    a = ap.parse_args()
    M = sio.loadmat(HERE / "results_physics" / a.model / "leg_samples.mat")
    qh = np.arange(-48, 75.1, a.step)                                 # the firmware's joint limits: hip -50..75
    qk = np.arange(a.knee_min, 15.1, a.step)                          # knee: the servo allows -85.5..+15
    leans = a.leans
    stances = [(0, 0), (-8, 0), (8, 0), (4, -8), (-6, 8)]             # standing leg: hip, knee [deg]
    if a.quick:
        stances = stances[:1]
    print(f"swing poses: hip {qh[0]:g}..{qh[-1]:g}, knee {qk[0]:g}..{qk[-1]:g} deg in {a.step:g} deg steps; behind / ahead = {a.apart:g} mm from the standing foot")
    print("smallest gap [mm] on the best way past the standing leg (about 0 = the legs touch; below 3 = too close to call):")
    print("  lean [deg]   " + "  ".join(f"st {s[0]:+d}/{s[1]:+d}" for s in stances) + "    lift needed on that way [mm]"
          "    nearest clean spot on the floor behind / ahead [mm] (standing leg straight)")
    keep = {}
    for lean in leans:
        row, lifts = [], []
        for s in stances:
            gap, lift, ahead = one_lean(M, np.deg2rad(lean), np.array(s, float), qh, qk)
            ok = gap >= 0
            start = ok & (ahead <= -a.apart / 1e3)
            goal = ok & (ahead >= a.apart / 1e3)
            w = widest(gap, start, goal) if start.any() and goal.any() else -1.0
            row.append(w)
            # lowest foot lift among the poses on a way of that width where the swing foot is beside the standing foot
            if w > 0:
                beside = ok & (gap >= w - 1e-9) & (np.abs(ahead) < 0.010)
                lifts.append(lift[beside].min() if beside.any() else np.nan)
            else:
                lifts.append(np.nan)
            keep[(lean, s)] = (gap, lift, ahead)
        gap, lift, ahead = keep[(lean, stances[0])]
        down = (gap >= 0.003) & (lift < 0.006)                        # foot within 6 mm of the floor, 3 mm clear of everything
        bh = -ahead[down & (ahead < 0)]
        fw = ahead[down & (ahead > 0)]
        spots = f"{1e3*bh.min():.0f} / {1e3*fw.min():.0f}" if bh.size and fw.size else "none"
        print(f"  {lean:5.1f}        " + "  ".join(f"{1e3*w:8.1f}" if w >= 0 else "    none" for w in row)
              + "      " + ", ".join("-" if np.isnan(v) else f"{1e3*v:.0f}" for v in lifts) + "      " + spots)
    if a.plot:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        fig, ax = plt.subplots(1, 3, figsize=(16, 4.8))
        for axx, lean in zip(ax, [l for l in (0, 3, 7.5) if l in leans] or leans[:3]):
            gap, lift, ahead = keep[(lean, (0, 0))]
            g = np.where(gap < 0, np.nan, gap * 1e3)
            im = axx.pcolormesh(qk, qh, g, vmin=0, vmax=15, cmap="RdYlGn", shading="nearest")
            axx.contour(qk, qh, ahead * 1e3, levels=[-a.apart, 0, a.apart], colors="k", linewidths=0.8, linestyles=["--", "-", "--"])
            axx.contour(qk, qh, np.where(gap < 0, 0, gap * 1e3), levels=[3.0], colors="b", linewidths=1.2)
            axx.set_xlabel("swing knee [deg] (- = folded)"); axx.set_ylabel("swing hip [deg] (+ = forward)")
            axx.set_title(f"lean {lean:g} deg: gap to the standing leg, battery, chassis [mm]")
            fig.colorbar(im, ax=axx)
        fig.suptitle("Swing foot past the standing leg. Black: swing foot beside the standing foot (solid), 40 mm behind / ahead (dashed). "
                     "Blue: 3 mm gap. Grey: below the floor.", fontsize=9)
        fig.tight_layout()
        out = HERE / "results_physics" / a.model / ("swing_pass_map.png" if a.knee_min > -86 else f"swing_pass_map_knee{-a.knee_min:.0f}.png")
        fig.savefig(out, dpi=110)
        print("plot:", out)


if __name__ == "__main__":
    main()
