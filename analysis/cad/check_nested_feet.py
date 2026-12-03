"""check_nested_feet.py - smallest gap between the two nested feet (112-A left frame foot, 113-A right pad foot), from the
print STLs, with both feet flat on the floor. Everything of each shin below 12 mm is taken (plates and the old foot).
Frame: X sideways from the body midline (left +), Z fore-aft, Y up. The right foot is the part turned half a turn about
the vertical. Cases: the right foot 0 / +20 / -20 mm fore-aft from the left one (a full step is 20 mm), and shifted inward
(toward the left foot) as the hips give sideways. Run from the repo root: python analysis/cad/check_nested_feet.py"""
import glob, struct
import numpy as np
from scipy.spatial import cKDTree

MID = 40.95   # part y of the body midline is -40.95


def tris(f):
    b = open(f, 'rb').read(); n = struct.unpack('<I', b[80:84])[0]
    a = np.frombuffer(b, dtype=np.dtype([('n', '<3f4'), ('v', '<9f4'), ('a', '<u2')]), count=n, offset=84)
    return a['v'].reshape(-1, 3, 3).astype(float)


def sample(T, step=1.0):
    out = []
    for t in T:
        if t[:, 2].min() > 12:
            continue
        e1, e2 = t[1] - t[0], t[2] - t[0]
        n = int(max(np.linalg.norm(e1), np.linalg.norm(e2)) / step) + 1
        u, v = np.meshgrid(np.linspace(0, 1, n + 1), np.linspace(0, 1, n + 1))
        m = u + v <= 1.0 + 1e-9
        p = t[0] + u[m][:, None] * e1 + v[m][:, None] * e2
        out.append(p[p[:, 2] <= 12])
    return np.vstack(out)


L = sample(tris(glob.glob('STL for printing/112-A*')[0]))
R = sample(tris(glob.glob('STL for printing/113-A*')[0]))
Lw = np.c_[L[:, 1] + MID, L[:, 2], L[:, 0]]                 # X, Y, Z
tree = cKDTree(Lw)
print(f"points: left {len(L)}, right {len(R)} (1 mm grid on the faces below 12 mm)")
print("fore-aft offset, inward shift -> smallest gap [mm]")
for dz in (0, 20, -20, 25, -25):
    row = []
    for dx in (0, 5, 10, 15, 18):
        Rw = np.c_[-(R[:, 1] + MID) + dx, R[:, 2], -R[:, 0] + dz]
        d, _ = tree.query(Rw)
        row.append(f"{dx:2d} mm: {d.min():5.1f}")
    print(f"  right foot {dz:+3d} mm fore-aft | inward " + " | ".join(row))
