"""section_revK_hip.py - cut through the left hip of rev K, 3 mm in front of the hip axis, seen from the front.

Shows how thigh 104-E mates: its collar under the pad of hip body 106-B next to the servo (inside bearing), and its
journal in the round ring of support leg 108-C (outside bearing). Hip coordinates (mm): x out from the robot's
midline, y up from the hip axis; the cut plane is z = 3 (the collar's slot and the screw holes are at z = 0).
Writes analysis/cad/mockups/revK_hip_section.png.      python section_revK_hip.py [--thigh "104-F ... .STL"]
"""
import argparse
import os
import struct

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from matplotlib.collections import LineCollection

HERE = os.path.dirname(os.path.abspath(__file__))
STL = os.path.join(os.path.dirname(os.path.dirname(HERE)), "STL for printing")
MID, HY, HZ = 687.9, 910.61, 1303.13
ap = argparse.ArgumentParser()
ap.add_argument("--thigh", default="104-E thigh linkage stiff hubs (print 1).STL")
ap.add_argument("--z", type=float, default=3.2)   # not a multiple of 0.5: the pad's facets have vertices there
ap.add_argument("--body", default="106-B hip support body left (print 1).STL")
ap.add_argument("--out", default="revK_hip_section.png")
a = ap.parse_args()


def load(path):
    b = open(path, "rb").read(); n = struct.unpack("<I", b[80:84])[0]
    return np.frombuffer(b, dtype=np.dtype([("n", "<f4", 3), ("v", "<f4", (3, 3)), ("a", "<u2")]), count=n, offset=84)["v"].astype(float)


def cut(tri, z):
    """segments (x, y) of the mesh in the plane z"""
    out = []
    lo, hi = tri[:, :, 2].min(1), tri[:, :, 2].max(1)
    for t in tri[(lo < z) & (hi > z)]:
        pts = []
        for p, q in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
            if (p[2] - z) * (q[2] - z) < 0:
                f = (z - p[2]) / (q[2] - p[2]); pts.append(p[:2] + f * (q[:2] - p[:2]))
        if len(pts) == 2:
            out.append(pts)
    return np.array(out)


def frame(tri, fx, fy, fz):
    """part coordinates -> hip coordinates: each f is (axis index, sign, offset)"""
    return np.stack([s * tri[:, :, i] + o for i, s, o in (fx, fy, fz)], axis=2)


X, Y, Z = 0, 1, 2
parts = [
    ("chassis wall", "#555555", load(os.path.join(HERE, "renders_revJ", "stl_supports", "asm - 101-J arduino chassis revJ hardware-1.STL")) - [MID, HY, HZ]),
    ("hip servo", "#b08a00", load(os.path.join(HERE, "renders_revJ", "stl_supports", "asm - ServoMotor 2-6.STL")) - [MID, HY, HZ]),
    ("hip body " + a.body[:5], "#12805c", frame(load(os.path.join(STL, a.body)), (Y, -1, 46), (X, 1, 0), (Z, 1, 0))),
    ("thigh " + a.thigh[:5], "#d0342c", frame(load(os.path.join(STL, a.thigh)), (Y, -1, 62), (Z, 1, -100), (X, 1, 0))),
    ("support leg 108-C", "#e08a1e", frame(load(os.path.join(STL, "108-C support leg round ring (print 4).STL")), (Y, 1, 76), (X, 1, 0), (Z, -1, 0))),
]
fig, ax = plt.subplots(figsize=(11, 8.5), dpi=130)
for name, col, tri in parts:
    s = cut(tri, a.z)
    if len(s):
        ax.add_collection(LineCollection(s, colors=col, linewidths=2.0 if "thigh" in name else 1.4, label=name))
ax.axhline(0, color="#999999", lw=0.8, ls="-."); ax.text(79.5, 0.6, "hip axis", color="#777777", fontsize=9, ha="right")
ax.set_xlim(34, 82); ax.set_ylim(-32, 40); ax.set_aspect("equal")
ax.set_xlabel("mm out from the robot's midline"); ax.set_ylabel("mm above the hip axis")
note = dict(fontsize=10, arrowprops=dict(arrowstyle="->", color="#222222", lw=1.0), color="#111111")
if a.thigh.startswith("104-E"):
    ax.annotate("INSIDE BEARING\nthigh collar (r 19.6) under\nthe body's pad (r 19.8)", xy=(54.8, 19.7), xytext=(35, 34), **note)
else:
    if a.body.startswith("106-C"):
        ax.annotate("INSIDE BEARING\nthigh plate's round top (r 20.0)\nunder the body's second pad (r 20.2)", xy=(59.5, 20.1), xytext=(35, 34), **note)
    else:
        ax.annotate("pad of " + a.body[:5] + ": nothing under it\n(this thigh has no collar)", xy=(54.5, 20.5), xytext=(35, 34), **note)
ax.annotate("OUTSIDE BEARING\nthigh journal (dia 12.0) in the\nleg's round ring (bore 12.3)", xy=(70, -6.1), xytext=(63, -24), **note)
ax.annotate("hub rim, 8 mm tall,\nwith the well for the ring", xy=(66, 15), xytext=(66, 33.5), **note)
ax.annotate("servo spline and horn\n(drive only)", xy=(57.5, 1.5), xytext=(35, -14), **note)
ax.annotate("thigh plate", xy=(59.5, -22), xytext=(49, -27.5), **note)
ax.set_title(f"Rev K left hip, cut {a.z:g} mm in front of the hip axis, seen from the front: how {a.thigh[:5]} is held", fontsize=12)
ax.legend(loc="center left", bbox_to_anchor=(1.02, 0.5), fontsize=9, framealpha=0.95)
ax.grid(True, color="#e6e6e6", lw=0.5)
out = os.path.join(HERE, "mockups", a.out)
fig.tight_layout(); fig.savefig(out); print(out)
