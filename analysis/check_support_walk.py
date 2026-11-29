"""check_support_walk.py <run> [<run> ...] [--every 4] - do the hip and knee supports clear everything in a simulated walk?

The physics simulation knows nothing of the supports (and lets parts pass through each other anyway). This check takes
every component of the trial assembly "walker assy revJ hip support" (one STL each, in assembly coordinates, from
cad/export_support_stls.ps1 -> cad/renders_revJ/stl_supports), sorts them into the five bodies of the robot

  torso      chassis, boards, battery, bracket, holder, hip servos, HIP support bodies and outer legs, their screws
  thigh L/R  thigh, knee servo, KNEE support body and inner leg, the horn at the hip and the screws on the thigh
  shin L/R   shin with its foot and boss, the horn at the knee and its screws

and moves the legs as the simulation did (results_physics/<run>/motion.csv: hip and knee angles, the sideways give of
each leg; the same kinematics as check_leg_contact.py). At every sample it finds the smallest distance between
  - the left leg and the right leg,
  - each shin and the torso,
  - each thigh body and the torso, leaving out the hip joint itself (thigh-body points within 21 mm of the hip axis),
  - each shin and its own thigh body, leaving out the knee joint itself (shin points within 21 mm of the knee axis).
Surface points are about 1.5 mm apart, so a printed gap can be up to about 1 mm more than the true one; 0 = contact.
The assembly has the thighs 2 mm further out than the simulation's model; the angles are the simulation's.
"""
import argparse
import glob
import os
import re
import struct
import sys
import time
from pathlib import Path

import numpy as np
import scipy.io as sio
from scipy.spatial import cKDTree

import check_leg_contact as clc

HERE = Path(__file__).resolve().parent
STLDIR = HERE / "cad" / "renders_revJ" / "stl_supports"
MID, HY, HZ = 687.86, 910.57, 1303.13                 # midline and hip axis in assembly coordinates [mm]


def load(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[80:84])[0]
    d = np.frombuffer(b, dtype=np.dtype([("n", "<f4", 3), ("v", "<f4", (3, 3)), ("a", "<u2")]), count=n, offset=84)
    return d["v"].astype(float) - np.array([MID, HY, HZ])


def points(tri, step=1.5):
    P = [tri.reshape(-1, 3)]
    for a, b, c in tri:
        n = int(max(np.linalg.norm(b - a), np.linalg.norm(c - a)) / step)
        if n >= 2:
            u, w = np.meshgrid(np.linspace(0, 1, n + 1), np.linspace(0, 1, n + 1)); k = (u + w) <= 1
            P.append(a + np.outer(u[k], b - a) + np.outer(w[k], c - a))
    P = np.vstack(P)
    _, keep = np.unique(np.floor(P / step).astype(np.int64), axis=0, return_index=True)     # one point per cell of 'step' mm
    return P[keep]


def body_of(name, c):
    """which of the five bodies a component belongs to, from its name and its centre c (hip frame, mm)"""
    side = "L" if c[0] > 0 else "R"
    hipzone = c[1] > -45
    if re.match(r"^(101|102|103|106|107|201|202|203|207|208|Arduino|XT30)", name):
        return "torso"
    if name.startswith("104"):
        return "thigh" + side
    if name.startswith("105"):
        return "shin" + side
    if name.startswith(("109", "110")):
        return "thigh" + side
    if name.startswith(("108", "ServoMotor")):
        return "torso" if hipzone else "thigh" + side
    if hipzone:                                        # screws, nuts, horns near the hip
        if c[1] > 20 or abs(c[0]) < 54:                # tongue screws from the top; tab screws and nuts on the wall
            return "torso"
        return "thigh" + side                          # the horn and the screws on the thigh
    if c[2] > 15 or abs(c[0]) > 49.5:                  # knee: tongue screws from the front; tab screws and their nuts
        return "thigh" + side
    return "shin" + side                               # the horn at the knee and its screws


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("runs", nargs="+")
    ap.add_argument("--every", type=int, default=4, help="use every n-th sample of motion.csv (100 Hz)")
    ap.add_argument("--rigid", action="store_true", help="ignore the sideways give of the legs")
    a = ap.parse_args()
    M = sio.loadmat(HERE / "results_physics" / "model_asbuilt" / "leg_samples.mat")
    K = 1e3 * M["K"].reshape(3, 1); hipX = 1e3 * M["hipX"].ravel()
    files = sorted(glob.glob(str(STLDIR / "asm - *.STL")))
    if not files:
        sys.exit(f"no STLs in {STLDIR}: run cad/export_support_stls.ps1")
    B = {k: [] for k in ("torso", "thighL", "thighR", "shinL", "shinR")}
    N = {k: [] for k in B}; names = []
    for f in files:
        nm = os.path.basename(f)[6:-4]; P = points(load(f)); c = (P.min(0) + P.max(0)) / 2
        b = body_of(nm, c); names.append(nm)
        B[b].append(P); N[b].append(np.full(len(P), len(names) - 1))
    for k in B:
        parts = sorted({re.sub(r"-\d+$", "", names[i[0]]).split(" ")[0] for i in N[k]})
        B[k] = np.vstack(B[k]).T; N[k] = np.concatenate(N[k])
        print(f"{k:7s}: {B[k].shape[1]:6d} points, {len(set(N[k]))} components ({', '.join(parts)})")
    rk = {s: np.hypot(B["shin" + s][1] - K[1], B["shin" + s][2] - K[2]) > 21.0 for s in "LR"}   # shin points outside the knee joint
    rh = {s: np.hypot(B["thigh" + s][1], B["thigh" + s][2]) > 21.0 for s in "LR"}             # thigh-body points outside the hip joint
    ttree = cKDTree(B["torso"].T)
    # speed: the legs can only meet on their inboard sides (points within 45 mm of the midline or across it), and a shin
    # moves against its own thigh by the knee angle alone, so the thigh's tree is built once
    XIN = 45.0
    fin = {"thighL": B["thighL"][0] < XIN, "shinL": B["shinL"][0] < XIN, "thighR": B["thighR"][0] > -XIN, "shinR": B["shinR"][0] > -XIN}
    thtree = {s: cKDTree(B["thigh" + s].T) for s in "LR"}
    print("points used for leg against leg: left %d, right %d" % (fin["thighL"].sum() + fin["shinL"].sum(), fin["thighR"].sum() + fin["shinR"].sum()), flush=True)

    def place(s, th_h, th_k, rho):
        i = 0 if s == "L" else 1
        h = np.array([[hipX[i]], [0.0], [0.0]]); Rz = clc.rot_z(rho)
        th = clc.rot_x(th_h) @ B["thigh" + s]
        sh = clc.rot_x(th_h) @ K + clc.rot_x(th_h + th_k) @ (B["shin" + s] - K)
        return h + Rz @ (th - h), h + Rz @ (sh - h)

    for run in a.runs:
        rp = Path(run) if Path(run).is_absolute() else HERE / "results_physics" / run
        D = np.genfromtxt(rp / "motion.csv", delimiter=",", names=True)
        idx = np.arange(0, len(D), a.every)
        TH = np.array([-0.027693, 0.019293])
        print(f"\nrun {rp.name}: {len(idx)} samples, {D['t_s'][0]:.1f}..{D['t_s'][-1]:.1f} s; hip {np.degrees(TH[0] - D['thLh']).min():+.0f}..{np.degrees(TH[0] - D['thLh']).max():+.0f} deg, "
              f"knee {np.degrees(TH[1] - D['thLk']).min():+.0f}..{np.degrees(TH[1] - D['thLk']).max():+.0f} deg, sideways give up to {np.degrees(max(np.abs(D['rhoL']).max(), np.abs(D['rhoR']).max())):.1f} deg"
              + ("  (give ignored)" if a.rigid else ""))
        best = {}                                                           # pair -> (gap, t, name a, name b)

        def note(pair, d, ia, ib, na, nb, t):
            k = d.argmin()
            if pair not in best or d[k] < best[pair][0]:
                best[pair] = (d[k], t, names[na[k]], names[nb[ib[k]]])

        hist = {p: [] for p in ("left leg - right leg",)}
        t_start = time.time()
        for cnt, i in enumerate(idx):
            if cnt and cnt % 100 == 0:
                print(f"  ... {cnt} of {len(idx)} samples, {time.time() - t_start:.0f} s", flush=True)
            r = D[i]; t = r["t_s"]
            rl, rr = (0.0, 0.0) if a.rigid else (r["rhoL"], r["rhoR"])
            tL, sL = place("L", r["thLh"], r["thLk"], rl); tR, sR = place("R", r["thRh"], r["thRk"], rr)
            legL = np.hstack([tL[:, fin["thighL"]], sL[:, fin["shinL"]]]); nL = np.concatenate([N["thighL"][fin["thighL"]], N["shinL"][fin["shinL"]]])
            legR = np.hstack([tR[:, fin["thighR"]], sR[:, fin["shinR"]]]); nR = np.concatenate([N["thighR"][fin["thighR"]], N["shinR"][fin["shinR"]]])
            d, j = cKDTree(legR.T).query(legL.T); note("left leg - right leg", d, None, j, nL, nR, t); hist["left leg - right leg"].append(d.min())
            for s, th, sh in (("L", tL, sL), ("R", tR, sR)):
                side = "left" if s == "L" else "right"
                d, j = ttree.query(sh.T); note(f"{side} shin - torso", d, None, j, N["shin" + s], N["torso"], t)
                m = rh[s]; d, j = ttree.query(th[:, m].T); note(f"{side} thigh body - torso (hip joint left out)", d, None, j, N["thigh" + s][m], N["torso"], t)
                m = rk[s]; thk = r["thLk"] if s == "L" else r["thRk"]
                d, j = thtree[s].query((K + clc.rot_x(thk) @ (B["shin" + s][:, m] - K)).T); note(f"{side} shin - its thigh body (knee joint left out)", d, None, j, N["shin" + s][m], N["thigh" + s], t)
        print("smallest gap over the run [mm], when, and between which components:")
        for p in sorted(best):
            g, t, na, nb = best[p]
            print(f"  {p:48s} {g:5.1f} at {t:6.2f} s   {na}  <->  {nb}")
        h = np.array(hist["left leg - right leg"])
        print(f"  left leg - right leg under 3 mm for {100 * np.mean(h < 3):.1f} % of the run, under 1 mm for {100 * np.mean(h < 1):.1f} %")


if __name__ == "__main__":
    main()
