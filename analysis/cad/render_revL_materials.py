"""render_revL_materials.py  - pictures of assembly rev L coloured by print material (2026-12-05).

User: "show me a picture of the assembly with all abs parts yellow and the cf parts black and one where the chassis and
battery holder are black too". From the per-component STLs of renders_revL/stl (export_revL_stls.ps1 + fill_mirrored_stls.py).
  revL_materials_A.png  ABS parts yellow, ABS-CF parts (104, 105, 111) black
  revL_materials_B.png  the same with the chassis (101) black as well (2026-12-05: the battery holder back to yellow, user)
Servos, boards, battery and hardware in neutral greys.
"""
import glob
import os
import struct

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from mpl_toolkits.mplot3d.art3d import Poly3DCollection

HERE = os.path.dirname(os.path.abspath(__file__))
STL = os.path.join(HERE, "renders_revL", "stl")
OUT = os.path.join(HERE, "renders_revL")
YELLOW, BLACK = np.array([0.83, 0.62, 0.22]), np.array([0.13, 0.13, 0.14])     # gold (2026-12-05, user: "make the yellow gold")
SERVO, BOARD, METAL = np.array([0.20, 0.35, 0.65]), np.array([0.10, 0.45, 0.30]), np.array([0.62, 0.62, 0.64])


def load(p):
    b = open(p, "rb").read(); n = struct.unpack("<I", b[80:84])[0]
    return np.frombuffer(b, dtype=np.dtype([("n", "<f4", 3), ("v", "<f4", (3, 3)), ("a", "<u2")]), count=n, offset=84)["v"].astype(float)


def colour(name, black_extra):
    num = name[:3]
    if num in ("104", "105", "111"):
        return BLACK
    if num in black_extra:
        return BLACK
    if num in ("101", "102", "103", "106", "107", "108", "109", "110"):
        return YELLOW
    if name.startswith("ServoMotor"):
        return SERVO
    if name.startswith("Arduino") or name.startswith("XT30"):
        return BOARD
    return METAL                                   # screws, nuts, horns


parts = []
for f in sorted(glob.glob(os.path.join(STL, "asm - *.STL"))):
    parts.append((os.path.basename(f)[6:-4], load(f)))
allp = np.vstack([t.reshape(-1, 3) for _, t in parts])
mid = (allp.min(0) + allp.max(0)) / 2; R = (allp.max(0) - allp.min(0)).max() / 2


def draw(ax, black_extra, elev, azim, title):
    L = np.array([0.35, 0.8, 0.5]); L /= np.linalg.norm(L)
    for name, t in parts:
        # plot coordinates: x = assembly X, y = assembly Z (forward), z = assembly Y (up)
        tt = t[:, :, [0, 2, 1]]
        n = np.cross(tt[:, 1] - tt[:, 0], tt[:, 2] - tt[:, 0]); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
        base = colour(name, black_extra)
        shade = 0.45 + 0.55 * np.abs(n @ L[[0, 2, 1]])
        fc = np.clip(base[None, :] * shade[:, None] + (0.06 if base is BLACK else 0), 0, 1)
        ax.add_collection3d(Poly3DCollection(tt, facecolors=fc, edgecolors="none"))
    c = mid[[0, 2, 1]]
    ax.set_xlim(c[0] - R, c[0] + R); ax.set_ylim(c[1] - R, c[1] + R); ax.set_zlim(c[2] - R, c[2] + R)
    ax.set_box_aspect((1, 1, 1)); ax.view_init(elev, azim); ax.set_axis_off(); ax.set_title(title, fontsize=12)


for tag, extra, head in (("A", (), "ABS parts gold, carbon-fibre ABS parts (104 thighs, 105 / 111 shins) black"),
                         ("B", ("101",), "Same, with the chassis (101) black too")):
    fig = plt.figure(figsize=(16, 9), facecolor="white")
    draw(fig.add_subplot(1, 2, 1, projection="3d"), extra, 18, -60, "front-left")
    draw(fig.add_subplot(1, 2, 2, projection="3d"), extra, 18, 120, "rear-right")
    fig.suptitle("Walker rev L: " + head + "\nservos blue, boards green, screws / nuts / horns grey", fontsize=13)
    fig.tight_layout()
    out = os.path.join(OUT, f"revL_materials_{tag}.png"); fig.savefig(out, dpi=110, facecolor="white"); plt.close(fig)
    print("wrote", out)
