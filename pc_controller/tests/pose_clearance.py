"""pose_clearance.py  - smallest gaps between the robot's parts (CAD meshes) over a range of symmetric rest poses.

For hip split +-h (left +h, right -h) and both knees at k, it samples points on every triangle of each body
(thighs, shins with feet, torso incl. battery holder) and reports the closest approach of: left leg - right leg,
each leg - torso (minus the hip joint itself, where they are meant to touch). Uses render_pose.posed().
"""
import itertools
import sys
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import render_pose as rp  # noqa: E402
import json  # noqa: E402

RIG = json.load(open(rp.D / "Resources" / "rig.json"))


def body_points(q, step=0.0015):
    """posed sample points per body (metres): vertices plus points spread over each triangle"""
    meshes = rp.posed(q)
    pts = {}
    for (v, f, _), m in zip(meshes, RIG["meshes"]):
        P = [v]
        for tri in f:
            if len(tri) < 3:
                continue
            a, b, c = v[tri[0]], v[tri[1]], v[tri[2]]
            n = int(max(np.linalg.norm(b - a), np.linalg.norm(c - a)) / step)
            if n >= 2:
                u, w = np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 1, n))
                k = (u + w) <= 1
                P.append(a + np.outer(u[k], b - a) + np.outer(w[k], c - a))
        pts.setdefault(m["body"], []).append(np.vstack(P))
    return {k: np.vstack(v) for k, v in pts.items()}


def gap(A, B, exclude_near=None, r=0.012):
    """closest distance between point sets A and B [mm]; points within r of exclude_near (a joint) are skipped"""
    if exclude_near is not None:
        A = A[np.linalg.norm(A - exclude_near, axis=1) > r]
        B = B[np.linalg.norm(B - exclude_near, axis=1) > r]
    d, _ = cKDTree(B).query(A, k=1)
    return 1000 * d.min()


def check(h, k):
    q = [h, k, -h, k]
    P = body_points(q)
    legL = np.vstack([P["thighL"], P["shinL"]])
    legR = np.vstack([P["thighR"], P["shinR"]])
    flip = np.array([-1.0, 1.0, 1.0])
    hipL, hipR = np.array(RIG["hipL"]) * flip, np.array(RIG["hipR"]) * flip
    return {"legs": gap(legL, legR),
            "L-torso": gap(legL, P["torso"], hipL, 0.03),
            "R-torso": gap(legR, P["torso"], hipR, 0.03)}


if __name__ == "__main__":
    for h, k in itertools.product([6.0, 7.0, 7.5, 8.0, 9.0, 10.0, 12.0], [0.0]):
        g = check(h, k)
        print(f"hips +-{h:4.1f}, knees {k:+5.1f}:  leg-leg {g['legs']:5.1f} mm   left leg-torso {g['L-torso']:5.1f} mm"
              f"   right leg-torso {g['R-torso']:5.1f} mm", flush=True)
