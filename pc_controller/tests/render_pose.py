"""render_pose.py [qLh qLk qRh qRk] [--out file.png] [--title text]  - render the rev J robot (CAD meshes from the Unity
project) at the given team joint angles [deg] (default: the rest pose 7.5 0 -7.5 0), side, front and 3/4 views.

Axes as the SolidWorks assembly (the OBJs keep them, Tools/export_unity_data.py): X lateral (LEFT leg at +X),
Y up, Z forward, right-handed; rig.json's pivots are in Unity's frame (x = -X). Each mesh is stored in the CAD pose,
where the joint angles are TH_CAD (gait.json); a joint turns by (q - TH_CAD) about X, + swinging the leg forward.
"""
import argparse
import json
import math
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
from mpl_toolkits.mplot3d.art3d import Poly3DCollection  # noqa: E402

D = Path(__file__).resolve().parents[2] / "unity" / "ABC_biped_anim" / "Assets" / "BipedData"
COL = {"printed": "#3a3a3a", "servo": "#2f5fa8", "horn": "#f2f2f2", "hardware": "#a0a0a0", "board": "#0f7a7a",
       "holder": "#5a5a5a", "xt30": "#e3c12b"}


def load_obj(p):
    v, f = [], []
    for ln in open(p):
        if ln.startswith("v "):
            v.append([float(x) for x in ln.split()[1:4]])
        elif ln.startswith("f "):
            f.append([int(t.split("/")[0]) - 1 for t in ln.split()[1:]])
    return np.array(v), f


def rx(deg):
    """forward swing by deg: a leg pointing down (0,-1,0) moves toward +Z (forward) - a right-handed turn of -deg about X"""
    a = math.radians(-deg)
    return np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])


def posed(q):
    rig = json.load(open(D / "Resources" / "rig.json"))
    th_cad = np.degrees(json.load(open(D / "Resources" / "gait.json"))["TH_CAD"])
    bodies = {}
    for leg, i in (("L", 0), ("R", 2)):
        flip = np.array([-1.0, 1.0, 1.0])                 # Unity x -> assembly X
        hip = np.array(rig["hip" + leg]) * flip
        Rt = rx(q[i] - th_cad[i])
        Rs = Rt @ rx(q[i + 1] - th_cad[i + 1])
        knee = hip + Rt @ (np.array(rig["knee" + leg]) * flip)
        bodies["thigh" + leg] = (Rt, hip)
        bodies["shin" + leg] = (Rs, knee)
    bodies["torso"] = (np.eye(3), np.zeros(3))
    out = []
    for m in rig["meshes"]:
        v, f = load_obj(D / m["file"])
        R, t = bodies[m["body"]]
        out.append((v @ R.T + t, f, COL.get(m["material"], "#777777")))
    return out


def draw(ax, meshes, elev, azim, title):
    for v, f, c in meshes:
        tris = [v[ff] for ff in f]
        pc = Poly3DCollection([[(p[2], p[0], p[1]) for p in t] for t in tris], facecolor=c, edgecolor="none", alpha=1.0)
        ax.add_collection3d(pc)
    allv = np.vstack([m[0] for m in meshes])
    z, x, y = allv[:, 2], allv[:, 0], allv[:, 1]
    r = max(np.ptp(z), np.ptp(x), np.ptp(y)) / 2
    cz, cx, cy = (z.max() + z.min()) / 2, (x.max() + x.min()) / 2, (y.max() + y.min()) / 2
    ax.set_xlim(cz - r, cz + r); ax.set_ylim(cx - r, cx + r); ax.set_zlim(cy - r, cy + r)
    ax.set_box_aspect((1, 1, 1))
    ax.view_init(elev=elev, azim=azim)
    ax.set_axis_off()
    ax.set_title(title, fontsize=11)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("q", nargs="*", type=float, default=[7.5, 0.0, -7.5, 0.0])
    ap.add_argument("--out", default=str(Path(__file__).resolve().parent / "logs_cam" / "rest_pose_model.png"))
    ap.add_argument("--title", default="")
    a = ap.parse_args()
    q = a.q
    meshes = posed(q)
    fig = plt.figure(figsize=(15, 6.2))
    # plot axes: X = robot forward (z), Y = robot left/right (x), Z = up (y)
    for k, (el, az, t) in enumerate(((0, 90, "side, from the robot's LEFT (forward = left)"),
                                     (0, 0, "front (robot facing you; its left leg on your right)"),
                                     (18, 125, "3/4 view from the front left"))):
        ax = fig.add_subplot(1, 3, k + 1, projection="3d")
        draw(ax, meshes, el, az, t)
    fig.suptitle(a.title or f"Rest pose: left hip {q[0]:+g}, left knee {q[1]:+g}, right hip {q[2]:+g}, "
                 f"right knee {q[3]:+g} deg  (hip + = thigh forward)", fontsize=13)
    fig.tight_layout()
    fig.savefig(a.out, dpi=110)
    print(a.out)


if __name__ == "__main__":
    main()
