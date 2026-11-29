"""check_knee_support.py [--shin-in 2] - fit check of an outer support at the KNEE, built from the hip support's shapes.

The knee servo sits on the thigh's inboard face exactly as the hip servo sits on the chassis wall (same servo, tabs on the
mounting face, the driven link 9..14 mm from it), only turned a quarter turn (the servo's long side runs along the thigh)
and facing the midline. So the hip support's shapes are tried at the knee as they are:
  body        left knee = the shape of 107-A (right-hip body), right knee = the shape of 106-A: foot plate on the knee
              servo's tabs, arch passing IN FRONT of the shin's round top (the shin folds backward, so the front is free);
  inner leg   108-B (same part), ring on a pivot boss on the shin's inboard face;
  shin        105-D = 105-C + that boss (104-D's boss), if its STL exists; otherwise 105-C.
Left knee coordinates (mm): x out from the midline, v up along the thigh from the knee axis, w forward (square to the thigh).
  --shin-in  the shin sits this many mm further from the thigh than in the model (the same offset as found at the hip).
Checks: body against the thigh and the knee servo; the shin swung about the knee from -110 deg (folded back) to +20 deg
against the body and the inner leg; the ring against the shin's ribs and horn screws. Picture: mockups/knee_support_preview.png
"""
import argparse, json, os, struct
import numpy as np

ap = argparse.ArgumentParser()
ap.add_argument("--shin-in", type=float, default=2.0)
ap.add_argument("--body", default="109-B knee support body left (print 1).STL", help="107-A ... = the hip body's shape, which hits the shin beyond 8 deg forward")
ap.add_argument("--leg", default="108-B hip support outer leg (print 2).STL")
ap.add_argument("--shin", default="105-E shin and foot knee boss relieved (print 2).STL")
ap.add_argument("--leg-len", type=float, default=30.0, help="the inner leg's length from the mounting face to its outside face")
A = ap.parse_args()
HERE = os.path.dirname(os.path.abspath(__file__))
STL = os.path.join(os.path.dirname(os.path.dirname(HERE)), "STL for printing")
asm = {c["name"]: c for c in json.loads(open(os.path.join(HERE, "assembly_transforms.json"), encoding="utf-8-sig").read())}
MID = 687.86
TH = asm["thigh linkage-2"]; K = np.array(TH["pos"]); Rth = np.array(TH["rot"]).reshape(3, 3, order="F")
VHAT = Rth @ np.array([0, 0, 1.0]); WHAT = -(Rth @ np.array([1.0, 0, 0]))        # thigh local z = up the thigh, -x = forward
XF = 55.0                                                                         # the thigh's inboard face


def load(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[80:84])[0]
    d = np.frombuffer(b, dtype=np.dtype([("n", "<f4", 3), ("v", "<f4", (3, 3)), ("a", "<u2")]), count=n, offset=84)
    return d["v"].astype(float)


def knee(tri_asm):
    d = tri_asm - K
    return np.stack([tri_asm[..., 0] - MID, d @ VHAT, d @ WHAT], -1)


def placed(tri, name):
    c = asm[name]; R = np.array(c["rot"]).reshape(3, 3, order="F"); p = np.array(c["pos"])
    return knee(tri @ R.T + p)


def inside(tri, pts):
    d = np.array([0.5377, 0.6413, 0.5472]); d /= np.linalg.norm(d)
    v0, e1, e2 = tri[:, 0], tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    h = np.cross(d, e2); a = (e1 * h).sum(1); ok = np.abs(a) > 1e-12; f = np.where(ok, 1.0 / np.where(ok, a, 1), 0)
    out = np.zeros(len(pts), bool)
    for i, p in enumerate(pts):
        s = p - v0; u = f * (s * h).sum(1); q = np.cross(s, e1); v = f * (q @ d); t = f * (e2 * q).sum(1)
        out[i] = (np.count_nonzero(ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 1e-9)) % 2) == 1
    return out


def samples(tri):
    p = [tri.reshape(-1, 3), tri.mean(1), (tri[:, 0] + tri[:, 1]) / 2, (tri[:, 1] + tri[:, 2]) / 2, (tri[:, 2] + tri[:, 0]) / 2]
    return np.unique(np.round(np.vstack(p), 3), axis=0)


def swing(pts, deg):
    """shin turned about the knee axis by deg (+ = its lower end forward)"""
    a = np.radians(deg); c, s = np.cos(a), np.sin(a)
    v, w = pts[..., 1], pts[..., 2]
    out = pts.copy(); out[..., 1] = c * v + s * w; out[..., 2] = c * w - s * v
    return out


# body: part X = arch direction, Y = 0 at the mounting face (part on -Y), Z as the tab line -> x = 55 + Y, v = Z, w = X
b = load(os.path.join(STL, A.body)); body = np.stack([XF + b[..., 1], b[..., 2], b[..., 0]], -1)
# inner leg: part X = arch direction, Y = 0 at its outside face, -> x = 55 - (len + Y), v = -Z, w = X
g = load(os.path.join(STL, A.leg)); leg = np.stack([XF - (A.leg_len + g[..., 1]), -g[..., 2], g[..., 0]], -1)
thigh = placed(load(os.path.join(STL, "104-D thigh linkage hip boss (print 2).STL")), "thigh linkage-2")
servo = placed(load(os.path.join(HERE, "team_parts", "micro_servo.STL")), "ServoMotor 2-5")
shin_file = A.shin                                        # 105-E: boss and relieved shoulders; 105-D (superseded/): boss only
if not os.path.exists(os.path.join(STL, shin_file)):
    shin_file = os.path.join("superseded", A.shin) if os.path.exists(os.path.join(STL, "superseded", A.shin)) else "105-C shin and foot M2 horn (print 2).stl"
shin = placed(load(os.path.join(STL, shin_file)), "shin and foot linkage ch2-2") - np.array([A.shin_in, 0.0, 0.0])
# the CAD pose has the shin a little off the thigh's line: find the knee angle that puts its foot straight under the knee
sv = shin.reshape(-1, 3)
print("shin: %s, moved %.1f mm inboard" % (shin_file, A.shin_in))
print("extents in left-knee coordinates [mm] (x from the midline, v up the thigh, w forward):")
for n, t in (("body", body), ("inner leg", leg), ("thigh 104-D", thigh), ("knee servo", servo), ("shin", shin)):
    v = t.reshape(-1, 3); print("  %-12s x %6.1f..%6.1f  v %7.1f..%6.1f  w %6.1f..%6.1f" % (n, *np.ravel(np.column_stack([v.min(0), v.max(0)]))))

bad = 0
pb = samples(body); ps = samples(servo); pt = samples(thigh); pt = pt[pt[:, 1] < 45]
n1 = inside(body, ps).sum(); n2 = inside(servo, pb).sum(); n3 = inside(body, pt).sum(); n4 = inside(thigh, pb).sum()
print("\nknee servo points inside the body %d of %d; body points inside the servo %d of %d" % (n1, len(ps), n2, len(pb)))
# the body sits ON the thigh's face (x 55): points of one inside the other by less than 0.15 mm are that shared face
deep_t = pt[inside(body, pt)]; deep_b = pb[inside(thigh, pb)]
d3 = (XF - deep_t[:, 0]).max() if len(deep_t) else 0.0; d4 = (deep_b[:, 0] - XF).max() if len(deep_b) else 0.0
print("thigh points inside the body %d of %d (deepest %.2f mm); body points inside the thigh %d (deepest %.2f mm): %s"
      % (n3, len(pt), d3, n4, d4, "the shared face only" if max(d3, d4) < 0.15 else "REAL OVERLAP"))
bad += n1 + n2 + (n3 + n4 if max(d3, d4) >= 0.15 else 0)
# the journal on the shin against the ring
rr = np.hypot(sv[:, 1], sv[:, 2]); jr = sv[(rr < 8) & (sv[:, 0] < 41.0 - A.shin_in - 2.2)]
if len(jr):
    print("journal on the shin: radius %.2f mm, from x %.1f to %.1f" % (np.hypot(jr[:, 1], jr[:, 2]).max(), jr[:, 0].max(), jr[:, 0].min()))
pl = samples(leg)
psh = samples(shin); near = psh[np.hypot(psh[:, 1], psh[:, 2]) < 60]              # only the top of the shin can reach the support
print("\nshin swung about the knee (points of one part inside the other; the journal within 6.2 mm of the axis left out):")
for ang in list(range(-110, 11, 10)) + [15, 20]:      # the knee's travel is -110 (firmware limit) to +15 deg; +20 is shown only
    p = swing(near, ang); tt = swing(shin, ang)
    pj = p[np.hypot(p[:, 1], p[:, 2]) > 6.2]
    a1 = inside(body, pj).sum(); a2 = inside(leg, pj).sum()
    a3 = inside(tt, pb[pb[:, 0] < 47]).sum(); plj = pl[np.hypot(pl[:, 1], pl[:, 2]) > 6.2]; a4 = inside(tt, plj).sum()
    print("  %+5d deg: shin in body %d, shin in inner leg %d, body in shin %d, inner leg in shin %d%s" % (ang, a1, a2, a3, a4, "   (beyond the knee's travel, not counted)" if ang > 15 else ""))
    bad += (a1 + a2 + a3 + a4) if ang <= 15 else 0
# clearances
r = np.hypot(sv[:, 1], sv[:, 2])
inb = sv[sv[:, 0] < sv[r < 21][:, 0].min() + 0.05]                                 # the shin's inboard face near the knee
print("\nshin plate at the knee: x %.1f..%.1f (round top radius %.1f)" % (41.0 - A.shin_in, 46.0 - A.shin_in, r[(sv[:, 1] > 0)].max()))
xp0 = 41.0 - A.shin_in                                                             # the shin plate's inboard face
ribs = sv[(sv[:, 0] < xp0 - 0.3) & (r > 9.2)]
if len(ribs):
    print("nearest point of the shin inboard of its plate (ribs, foot) to the knee axis: %.1f mm (the ring's point reaches 13.4 mm)" % np.hypot(ribs[:, 1], ribs[:, 2]).min())
lv = pl; rl = np.hypot(lv[:, 1], lv[:, 2])
print("inner leg: x %.2f..%.2f, ring face at x %.2f, bore radius %.2f" % (lv[:, 0].min(), lv[:, 0].max(), lv[rl < 14][:, 0].max(), rl[rl < 6.6].min() if (rl < 6.6).any() else -1))
print("arch nearest to the knee axis: %.1f mm (shin round top 20.0)" % np.hypot(pb[pb[:, 0] < 47][:, 1], pb[pb[:, 0] < 47][:, 2]).min())
# how close the shin comes to the body when the knee bends forward (fine surface points, 0.7 mm apart)
import sys
sys.path.insert(0, os.path.dirname(HERE))
from check_support_walk import points as fine_points
from scipy.spatial import cKDTree
fb = fine_points(body, 0.7); top = shin[(shin.mean(1)[:, 1] > -60)]; fs = fine_points(top, 0.7); fs = fs[np.hypot(fs[:, 1], fs[:, 2]) > 21.0]
tb = cKDTree(fb)
print("smallest gap between the shin (outside the joint) and the body: " + ", ".join("%.1f mm at %+d deg" % (tb.query(swing(fs, g))[0].min(), g) for g in (0, 10, 12, 15)))
print("\nRESULT: %s" % ("no interference found" if bad == 0 else "%d interfering sample points" % bad))

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from mpl_toolkits.mplot3d.art3d import Poly3DCollection


def draw(ax, tri, color, alpha=1.0):
    n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]); n /= np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]
    light = np.array([0.4, 0.5, 0.75]); sh = 0.55 + 0.45 * np.abs(n @ light / np.linalg.norm(light))
    base = np.array(matplotlib.colors.to_rgb(color))
    P = tri[:, :, [2, 0, 1]]                                   # plot axes: w (forward), x (out), v (up)
    ax.add_collection3d(Poly3DCollection(P, facecolors=np.clip(base[None, :] * sh[:, None], 0, 1), edgecolors="none", alpha=alpha))


fig = plt.figure(figsize=(20, 8.5))
views = [(15, -40, "From the front, inboard side", 0.0), (15, -140, "From the rear, inboard side", 0.0), (15, -40, "Pulled apart along the knee axis", 1.0)]
th = thigh[(thigh.mean(1)[:, 1] < 60)]; sn = shin[shin.mean(1)[:, 1] > -60]
for i, (el, az, title, ex) in enumerate(views):
    ax = fig.add_subplot(1, 3, i + 1, projection="3d")
    sh = lambda t, d: t + np.array([d, 0, 0])
    draw(ax, th, "#B4B2A9"); draw(ax, servo, "#5F5E5A"); draw(ax, sh(body, -14 * ex), "#1D9E75"); draw(ax, sh(sn, -34 * ex), "#D3D1C7"); draw(ax, sh(leg, -62 * ex), "#EF9F27")
    w0 = 45 + 30 * ex
    ax.set_xlim(-w0, w0); ax.set_ylim(40 - 30 * ex - w0, 40 - 30 * ex + w0); ax.set_zlim(-10 - w0, -10 + w0)
    ax.set_box_aspect((1, 1, 1)); ax.view_init(elev=el, azim=az); ax.set_axis_off(); ax.set_title(title, fontsize=20)
fig.suptitle("Knee support, left knee: body (green), inner leg (orange), shin (light gray), thigh and knee servo (dark)", fontsize=17)
out = os.path.join(HERE, "mockups", "knee_support_preview.png")
fig.savefig(out, dpi=90, bbox_inches="tight", facecolor="white"); print("preview:", out)
