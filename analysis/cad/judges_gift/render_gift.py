"""render_gift.py - 3-D picture of the gift STLs as printed (reads the files back, so it checks them too)."""
import glob, os, struct, sys
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt, numpy as np
from mpl_toolkits.mplot3d.art3d import Poly3DCollection
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")
COL = dict(gold=(0.83, 0.62, 0.22), black=(0.13, 0.13, 0.14), orange=(0.92, 0.51, 0.24), blue=(0.18, 0.37, 0.78))
def load(p):
    b = open(p, "rb").read(); n = struct.unpack("<I", b[80:84])[0]
    return np.frombuffer(b, dtype=np.dtype([("n", "<f4", 3), ("v", "<f4", (3, 3)), ("a", "<u2")]), count=n, offset=84)["v"].astype(float)
fig = plt.figure(figsize=(16, 8), facecolor="white")
for k, item in enumerate(("115-A", "116-A")):
    ax = fig.add_subplot(1, 2, k + 1, projection="3d")
    allv, tris, fcs = [], [], []
    el, az = np.radians(48), np.radians(-72)
    eye = np.array([np.cos(el) * np.cos(az), np.cos(el) * np.sin(az), np.sin(el)])
    for f in sorted(glob.glob(os.path.join(OUT, "4_colour", item + "*.stl"))):
        t = load(f); c = np.array(COL[f.rsplit("- ", 1)[1][:-4]])
        n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
        keep = n @ eye > 0                                   # back faces culled (one collection, depth-sorted)
        L = np.array([-0.3, 0.5, 0.8]); L /= np.linalg.norm(L)
        sh = 0.35 + 0.65 * np.clip(n[keep] @ L, 0, 1)
        tris.append(t[keep]); fcs.append(np.clip(c * sh[:, None] + 0.05, 0, 1))
        allv.append(t.reshape(-1, 3))
    ax.add_collection3d(Poly3DCollection(np.vstack(tris), facecolors=np.vstack(fcs), edgecolors="none"))
    v = np.vstack(allv); mid = (v.min(0) + v.max(0)) / 2; R = (v.max(0) - v.min(0)).max() / 2
    ax.set_xlim(mid[0] - R, mid[0] + R); ax.set_ylim(mid[1] - R, mid[1] + R); ax.set_zlim(mid[2] - R, mid[2] + R)
    ax.set_box_aspect((1, 1, 1)); ax.view_init(48, -72); ax.set_axis_off()
    ax.set_title({"115-A": "115-A keychain, 66 x 47 x 3.8 mm", "116-A": "116-A emblem, 120 x 100 x 3.8 mm"}[item], fontsize=13)
fig.suptitle("Judges' gift, 4-colour set read back from the STLs (gold base, logo 0.8 mm proud)", fontsize=14)
fig.tight_layout(); fig.savefig(os.path.join(OUT, "gift_render.png"), dpi=100, facecolor="white")
