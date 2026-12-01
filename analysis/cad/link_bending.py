"""link_bending.py <part.STL> [more.STL ...] [--moment 0.2] [--E 2000] [--z0 0 --z1 100]

How far does a leg link bend SIDEWAYS when the robot stands on one foot? (2026-11-29: the one-foot lean is 7 deg with
hip and knee supports fitted; the front picture shows the lean between the chassis and the standing leg.)

The link is cut into slices square to its length (the part's Z axis: 0 = lower hub / sole, 100 = upper hub). For each
slice the script fills the outline on a 0.1 mm grid and takes the second moment of area about the slice's own centroid
for bending out of the plate (Iy: the plate's thickness direction, part Y) and in the plate (Ix). With the same bending
moment M everywhere between the two joints (standing on one foot the weight of the rest of the robot hangs beside the
leg, so the moment hardly changes along the link), the angle between the link's two ends is

    angle = sum over slices of  M * dz / (E * I)

--moment  bending moment [N m]. 0.2 = 0.38 kg hanging 55 mm beside the standing hip.
--E       elastic modulus [MPa]. 2000 = printed ABS along the layers (SolidWorks' ABS: 2000).
Only bending of the link itself: no play in a servo, a horn or a pivot, and no twisting.
"""
import argparse
import struct
import sys

import numpy as np


def read_stl(path):
    raw = open(path, "rb").read()
    n = struct.unpack("<I", raw[80:84])[0]
    if len(raw) == 84 + 50 * n:
        a = np.frombuffer(raw, dtype=np.dtype([("n", "<f4", 3), ("v", "<f4", (3, 3)), ("a", "<u2")]), count=n, offset=84)
        return a["v"].astype(float)
    tri = []
    for ln in raw.decode("ascii", "replace").splitlines():
        p = ln.split()
        if p and p[0] == "vertex":
            tri.append([float(x) for x in p[1:4]])
    return np.array(tri).reshape(-1, 3, 3)


def section(tri, z, h=0.1):
    """Filled outline of the slice at z on a grid of h mm: returns area, box, centroid, Ix (in-plane), Iy (out of plane)."""
    zmin = tri[:, :, 2].min(axis=1); zmax = tri[:, :, 2].max(axis=1)
    t = tri[(zmin < z) & (zmax > z)]
    segs = []
    for a, b, c in t:
        pts = []
        for p, q in ((a, b), (b, c), (c, a)):
            if (p[2] - z) * (q[2] - z) < 0:
                f = (z - p[2]) / (q[2] - p[2]); pts.append(p[:2] + f * (q[:2] - p[:2]))
        if len(pts) == 2:
            segs.append((pts[0], pts[1]))
    if not segs:
        return None
    s = np.array(segs)                                   # n x 2 x 2 (x, y)
    x0, x1 = s[:, :, 0].min(), s[:, :, 0].max(); y0, y1 = s[:, :, 1].min(), s[:, :, 1].max()
    xs = np.arange(x0, x1, h) + h / 2
    A = Sx = Sy = Sxx = Syy = 0.0
    for x in xs:                                         # scan lines along y: crossings of the outline, even-odd fill
        p, q = s[:, 0, :], s[:, 1, :]
        m = (p[:, 0] - x) * (q[:, 0] - x) < 0
        if not m.any():
            continue
        f = (x - p[m, 0]) / (q[m, 0] - p[m, 0]); ys = np.sort(p[m, 1] + f * (q[m, 1] - p[m, 1]))
        for a, b in zip(ys[0::2], ys[1::2]):
            L = b - a
            A += L * h; Sx += x * L * h; Sy += (a + b) / 2 * L * h
            Sxx += x * x * L * h + L * h ** 3 / 12; Syy += (b ** 3 - a ** 3) / 3 * h
    cx, cy = Sx / A, Sy / A
    return dict(area=A, box=(x1 - x0, y1 - y0), Ix=Sxx - A * cx * cx, Iy=Syy - A * cy * cy)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("stl", nargs="+")
    ap.add_argument("--moment", type=float, default=0.2)
    ap.add_argument("--E", type=float, default=2000.0)
    ap.add_argument("--z0", type=float, default=0.0)
    ap.add_argument("--z1", type=float, default=100.0)
    ap.add_argument("--dz", type=float, default=2.0)
    a = ap.parse_args()
    for path in a.stl:
        tri = read_stl(path)
        lo, hi = tri.reshape(-1, 3).min(axis=0), tri.reshape(-1, 3).max(axis=0)
        print(f"\n{path.replace(chr(92), '/').split('/')[-1]}")
        print(f"  box x {lo[0]:.1f}..{hi[0]:.1f}  y {lo[1]:.1f}..{hi[1]:.1f}  z {lo[2]:.1f}..{hi[2]:.1f} mm")
        out = side = 0.0; worst = None
        print("     z    area   width x thick     Iy (out of plane)   Ix (in plane)")
        zs = np.arange(a.z0 + a.dz / 2, a.z1, a.dz)
        for i, z in enumerate(zs):
            s = section(tri, z)
            if s is None:
                continue
            out += a.moment * 1000 * a.dz / (a.E * s["Iy"]); side += a.moment * 1000 * a.dz / (a.E * s["Ix"])
            if worst is None or s["Iy"] < worst[1]:
                worst = (z, s["Iy"])
            if i % 5 == 2:
                print(f"  {z:5.1f} {s['area']:7.1f}   {s['box'][0]:5.1f} x {s['box'][1]:4.1f}   {s['Iy']:12.0f}   {s['Ix']:12.0f}")
        print(f"  weakest slice: z {worst[0]:.1f}, Iy {worst[1]:.0f} mm4")
        print(f"  BEND out of plane between z {a.z0:g} and {a.z1:g} at {a.moment} N m, E {a.E:g} MPa: {np.degrees(out):.2f} deg"
              f"   (in plane: {np.degrees(side):.3f} deg)")


if __name__ == "__main__":
    sys.exit(main())
