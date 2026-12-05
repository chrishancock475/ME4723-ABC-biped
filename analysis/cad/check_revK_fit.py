"""check_revK_fit.py - do the rev K links turn freely in their supports? From the print STLs (2026-11-29).

Hip (x out from the midline, y up from the hip axis, z forward; the thigh sits 2 mm out, faces at x 57 / 62):
    thigh 104-E swung -40 .. +60 deg about the hip axis against body 106-B and leg 108-C.
Knee (a inboard from the thigh's inboard face, w forward, v up the thigh from the knee axis):
    shin 105-F swung -70 (folded back) .. +20 deg about the knee axis against body 109-C and leg 108-C.
For every pose: points of each part's surface that lie INSIDE the other part (a collision), and the smallest distance
between the two surfaces (from about one sample point per 0.5 mm2, so good to roughly 0.3 mm).
Also the bearing numbers: collar radius against pad radius, and the gaps along the axis.
    python check_revK_fit.py            the parts of rev K's first build (104-E, 106-B, 105-F, 109-C, 108-C)
    python check_revK_fit.py --rev L    rev L (2026-12-04): 104-K, 106-D, 105-M, 109-D, 108-C
"""
import os
import struct

import sys

import numpy as np
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
STL = os.path.join(os.path.dirname(os.path.dirname(HERE)), "STL for printing")
RNG = np.random.default_rng(1)
REV = sys.argv[sys.argv.index("--rev") + 1] if "--rev" in sys.argv else "K"
NAMES = {"K": {"thigh": "104-E thigh linkage stiff hubs (print 1).STL", "body6": "106-B hip support body left (print 1).STL",
               "shin": "105-F shin and foot stiff hub (print 1).STL", "body9": "109-C knee support body left (print 1).STL"},
         "L": {"thigh": "104-K thigh linkage nut wells CF (print 2).STL", "body6": "106-D hip support body left nut pockets (print 1).STL",
               "shin": "105-M shin left nut wells CF (print 1).STL", "body9": "109-D knee support body left nut pockets (print 1).STL"}}[REV]


def load(name):
    f = os.path.join(STL, name)
    if not os.path.exists(f):
        f = os.path.join(STL, "superseded", name)          # parts of an older rev
    b = open(f, "rb").read()
    n = struct.unpack("<I", b[80:84])[0]
    d = np.frombuffer(b, dtype=np.dtype([("n", "<f4", 3), ("v", "<f4", (3, 3)), ("a", "<u2")]), count=n, offset=84)
    return d["v"].astype(float)


def remap(tri, cols, signs, offs):
    """joint coordinate k = offs[k] + signs[k] * part coordinate cols[k]"""
    return tri[:, :, cols] * np.array(signs) + np.array(offs)


def surface(tri, per_mm2=2.0, keep=None):
    """random points on the surface, about per_mm2 per mm2, plus the vertices; keep(points) -> mask"""
    e1, e2 = tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    area = 0.5 * np.linalg.norm(np.cross(e1, e2), axis=1)
    n = np.maximum(1, np.ceil(area * per_mm2).astype(int))
    idx = np.repeat(np.arange(len(tri)), n)
    r = RNG.random((len(idx), 2)); m = r.sum(1) > 1; r[m] = 1 - r[m]
    p = tri[idx, 0] + r[:, :1] * e1[idx] + r[:, 1:] * e2[idx]
    p = np.vstack([p, tri.reshape(-1, 3)])
    return p if keep is None else p[keep(p)]


def inside(tri, pts):
    """points inside a closed triangle mesh (ray along a skewed direction, crossings counted)"""
    if not len(pts):
        return np.zeros(0, bool)
    d = np.array([0.5377, 0.6413, 0.5472]); d /= np.linalg.norm(d)
    v0, e1, e2 = tri[:, 0], tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    h = np.cross(d, e2); a = (e1 * h).sum(1); ok = np.abs(a) > 1e-12; f = np.where(ok, 1.0 / np.where(ok, a, 1), 0)
    out = np.zeros(len(pts), bool)
    for i, p in enumerate(pts):
        s = p - v0; u = f * (s * h).sum(1); q = np.cross(s, e1); v = f * (q @ d); t = f * (e2 * q).sum(1)
        out[i] = (np.count_nonzero(ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 1e-9)) % 2) == 1
    return out


def turn(a, deg):
    """rotate about the joint axis (coordinate 0): a positive angle swings the link's lower end forward (+ coordinate 2)"""
    t = np.radians(deg); c, s = np.cos(t), np.sin(t)
    out = a.copy()
    out[..., 1] = c * a[..., 1] + s * a[..., 2]
    out[..., 2] = -s * a[..., 1] + c * a[..., 2]
    return out


def pair(link_tri, link_pts, fixed_tri, fixed_pts, tree, deg):
    lt, lp = turn(link_tri, deg), turn(link_pts, deg)
    lo, hi = fixed_pts.min(0) - 0.5, fixed_pts.max(0) + 0.5
    near = lp[np.all((lp > lo) & (lp < hi), axis=1)]
    dist = tree.query(near)[0].min() if len(near) else np.inf
    n1 = int(inside(fixed_tri, near[tree.query(near)[0] < 1.5]).sum()) if len(near) else 0
    llo, lhi = lp.min(0), lp.max(0)
    fp = fixed_pts[np.all((fixed_pts > llo) & (fixed_pts < lhi), axis=1)]
    if len(fp):
        lt_tree = cKDTree(lp); fp = fp[lt_tree.query(fp)[0] < 1.5]
    n2 = int(inside(lt, fp).sum()) if len(fp) else 0
    return dist, n1, n2


def run(title, link, fixed, angles):
    print(f"\n{title}")
    bad = 0
    link_tri, link_pts = link
    for name, (ft, fp) in fixed.items():
        tree = cKDTree(fp); row = []; worst = (np.inf, None)
        for deg in angles:
            dist, n1, n2 = pair(link_tri, link_pts, ft, fp, tree, deg)
            hit = n1 + n2
            bad += hit
            row.append(f"{deg:+4d}: {dist:4.2f}" + (f" HIT {hit}" if hit else ""))
            if dist < worst[0]:
                worst = (dist, deg)
        print(f"  against {name}: smallest gap {worst[0]:.2f} mm at {worst[1]:+d} deg")
        print("    " + "   ".join(row))
    return bad


def main():
    # ---- hip
    hub = lambda p: np.hypot(p[:, 1], p[:, 2]) < 36           # the link near its joint (y, z are the 2nd and 3rd coordinates)
    thigh = remap(load(NAMES["thigh"]), [1, 2, 0], [-1, 1, 1], [62, -100, 0])
    body6 = remap(load(NAMES["body6"]), [1, 0, 2], [-1, 1, 1], [46, 0, 0])
    leg_h = remap(load("108-C support leg round ring (print 4).STL"), [1, 0, 2], [1, 1, -1], [76, 0, 0])
    # ---- knee
    shin = remap(load(NAMES["shin"]), [1, 2, 0], [-1, 1, 1], [16, -100, 0])
    body9 = remap(load(NAMES["body9"]), [1, 2, 0], [-1, 1, 1], [0, 0, 0])    # a = -Y, v = Z, w = X (left body: model Z = v)
    leg_k = remap(load("108-C support leg round ring (print 4).STL"), [1, 2, 0], [1, 1, 1], [30, 0, 0])    # a = 30 + Y, v = Z, w = X
    for nm, t in (("thigh", thigh), ("body 106-B", body6), ("leg 108-C at the hip", leg_h), ("shin", shin), ("body 109-C", body9), ("leg 108-C at the knee", leg_k)):
        lo, hi = t.reshape(-1, 3).min(0), t.reshape(-1, 3).max(0)
        print(f"{nm:22s} box  {lo[0]:6.1f}..{hi[0]:6.1f}   {lo[1]:6.1f}..{hi[1]:6.1f}   {lo[2]:6.1f}..{hi[2]:6.1f}")

    S = lambda t, keep=None: (t, surface(t, keep=keep))
    bad = run("HIP: thigh 104-E about the hip axis (deg; + = knee forward). Coordinates x, y, z",
              S(thigh, hub), {"hip body 106-B": S(body6), "support leg 108-C": S(leg_h)}, range(-40, 61, 10))
    bad += run("KNEE: shin 105-F about the knee axis (deg; + = foot forward). Coordinates a, v, w",
               S(shin, hub), {"knee body 109-C": S(body9), "support leg 108-C": S(leg_k)}, range(-70, 21, 10))

    # ---- bearing numbers, measured on the meshes
    def radii(tri, x0, x1, rmin, rmax):
        p = surface(tri, per_mm2=4.0)
        p = p[(p[:, 0] > x0) & (p[:, 0] < x1)]; r = np.hypot(p[:, 1], p[:, 2])
        return r[(r > rmin) & (r < rmax)], p
    print("\nBEARINGS")
    for nm, link, body, face, pad_lo, sign in (("hip", thigh, body6, 57.0, 51.5, -1), ("knee", shin, body9, 11.0, 5.0, -1)):
        a0, a1 = (face - 3.8, face) if nm == "hip" else (face - 3.8, face)
        rc, _ = radii(link, a0 + 0.2, a1 - 0.2, 16.0, 21.0)
        bs = surface(body, per_mm2=4.0)                           # the pad's concave face: above the hip axis, below the knee axis
        bs = bs[(bs[:, 0] > pad_lo + 0.3) & (bs[:, 0] < pad_lo + 4.5) & ((bs[:, 1] > 12) if nm == "hip" else (bs[:, 1] < -15))]
        rp = np.hypot(bs[:, 1], bs[:, 2])
        lp = link.reshape(-1, 3); bp = body.reshape(-1, 3)
        sel = lp[(np.hypot(lp[:, 1], lp[:, 2]) > 16.5) & (np.hypot(lp[:, 1], lp[:, 2]) < 20) & (lp[:, 0] < face - 0.5)]
        if not len(sel):                                         # links from 104-F / 105-H on have no collar
            print(f"  {nm}: this link has no bearing collar (the plate's round top runs in the body's second pad)"); continue
        col_end = sel[:, 0].min()
        pad_pts = bp[(np.hypot(bp[:, 1], bp[:, 2]) > 19.5) & (np.hypot(bp[:, 1], bp[:, 2]) < 20.2) & ((bp[:, 1] > 12) if nm == "hip" else (bp[:, 1] < -15))]
        pad_end = pad_pts[:, 0].max()
        print(f"  {nm}: collar outer radius {rc.max():.2f} mm, pad inner radius {rp.min():.2f} mm -> radial play {rp.min() - rc.max():.2f} mm")
        print(f"       collar runs from the link's face ({face:g}) to {col_end:.2f}; pad ends at {pad_end:.2f} -> overlap along the axis {pad_end - col_end:.2f} mm, "
              f"gap pad end to the link's face {face - pad_end:.2f} mm")
    print("  ring: journal 12.0 in the bore 12.3 (as before), 11.7 mm long; ring r 9.5 in the hub rim's well r 10.5")
    print("  tilt play of a joint = play / distance between its two bearings: old (ring alone) 0.3 / 11.7 = 1.5 deg;")
    print("                         new (pad to mid-ring, about 15 mm apart) (0.2 + 0.15) / 15 = 1.3 deg at the worst, both at their limits")
    print("\nRESULT:", "NO COLLISION in any pose" if bad == 0 else f"{bad} COLLIDING POINTS")


if __name__ == "__main__":
    main()
