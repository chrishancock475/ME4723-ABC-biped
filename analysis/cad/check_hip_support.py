"""check_hip_support.py - fit check and preview of the outer hip support (106-A, 108-A, 104-D) from the print STLs.

Everything is put in hip coordinates (mm): x out from the midline (left side), y up from the hip axis, z forward.
  - the thigh 104-D is swung about the hip axis from -30 deg (back) to +60 deg (forward) and tested against the
    support body 106-A and the outer leg 108-A, both ways (points of one inside the other);
  - the servo and the chassis wall are tested against the support body;
  - the journal: boss radius against the bore, and the flange against the ring's face.
Writes analysis/cad/mockups/hip_support_preview.png.   python check_hip_support.py
  --leg-rev B --thigh-out 2   the outer leg 108-B against the thigh where it sits on the robot: 2 mm further out from the
                              midline than in the CAD model (2026-11-28). Preview: hip_support_preview_108-B.png.
Also checks that the outer leg's two screw holes stand over the pilot holes in the body's arch.
"""
import argparse, json, os, struct
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
STL = os.path.join(REPO, "STL for printing")
_ap = argparse.ArgumentParser()
_ap.add_argument("--leg-rev", default="A", help="rev of the outer leg 108 (A: outside face at x 74; B: at x 76)")
_ap.add_argument("--thigh-out", type=float, default=0.0, help="the thigh sits this many mm further out than in the CAD model")
ARGS = _ap.parse_args()
TO = ARGS.thigh_out                                   # shift of the thigh, mm outward
XO = {"A": 74.0, "B": 76.0}[ARGS.leg_rev]             # the outer leg's outside face
MID, HY, HZ = 687.9, 910.61, 1303.13
asm = {c["name"]: c for c in json.loads(open(os.path.join(HERE, "assembly_transforms.json"), encoding="utf-8-sig").read())}


def load(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[80:84])[0]
    d = np.frombuffer(b, dtype=np.dtype([("n", "<f4", 3), ("v", "<f4", (3, 3)), ("a", "<u2")]), count=n, offset=84)
    return d["v"].astype(float)


def placed(tri, name):
    c = asm[name]; R = np.array(c["rot"]).reshape(3, 3, order="F"); p = np.array(c["pos"])
    return tri @ R.T + p - np.array([MID, HY, HZ])


def inside(tri, pts):
    """points inside a closed triangle mesh: count crossings of a ray along a skewed direction"""
    d = np.array([0.5377, 0.6413, 0.5472]); d /= np.linalg.norm(d)
    v0, e1, e2 = tri[:, 0], tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    h = np.cross(d, e2); a = (e1 * h).sum(1); ok = np.abs(a) > 1e-12; f = np.where(ok, 1.0 / np.where(ok, a, 1), 0)
    out = np.zeros(len(pts), bool)
    for i, p in enumerate(pts):
        s = p - v0; u = f * (s * h).sum(1); q = np.cross(s, e1); v = f * (q @ d); t = f * (e2 * q).sum(1)
        out[i] = (np.count_nonzero(ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 1e-9)) % 2) == 1
    return out


def samples(tri, n_sub=1):
    """vertices, edge midpoints and centroids of the triangles"""
    p = [tri.reshape(-1, 3), tri.mean(1), (tri[:, 0] + tri[:, 1]) / 2, (tri[:, 1] + tri[:, 2]) / 2, (tri[:, 2] + tri[:, 0]) / 2]
    return np.unique(np.round(np.vstack(p), 3), axis=0)


def rot_hip(pts, deg):
    """thigh swung forward by deg about the hip axis (x): the knee (below) moves to +z"""
    a = np.radians(deg); c, s = np.cos(a), np.sin(a)
    y, z = pts[..., 1], pts[..., 2]
    out = pts.copy(); out[..., 1] = c * y + s * z; out[..., 2] = -s * y + c * z
    return out


body = load(os.path.join(STL, "106-A hip support body left (print 1).STL"))        # X = y, Y = 46 - x, Z = z
body = np.stack([46 - body[..., 1], body[..., 0], body[..., 2]], -1)
leg = load(os.path.join(STL, "108-%s hip support outer leg (print 2).STL" % ARGS.leg_rev))   # X = y, Y = x - XO, Z = -z
leg = np.stack([XO + leg[..., 1], leg[..., 0], -leg[..., 2]], -1)
thigh = placed(load(os.path.join(STL, "104-D thigh linkage hip boss (print 2).STL")), "thigh linkage-2")
thigh = thigh + np.array([TO, 0.0, 0.0])
# the CAD pose has the thigh 1.6 deg forward of straight down: turn it to exactly hanging first
thigh = rot_hip(thigh, -np.degrees(np.arctan2(1303.13 - 1300.36, 100.0)) * 0 )
servo = placed(load(os.path.join(HERE, "team_parts", "micro_servo.STL")), "ServoMotor 2-6")
chassis = placed(load(os.path.join(STL, "101-J arduino chassis revJ hardware (print 1).STL")), "arduino chassis-1")

print("extents in hip coordinates [mm]:")
for n, t in (("support body 106-A", body), ("outer leg 108-%s" % ARGS.leg_rev, leg), ("thigh 104-D", thigh), ("hip servo", servo)):
    v = t.reshape(-1, 3); print("  %-20s x %6.1f..%6.1f  y %7.1f..%6.1f  z %6.1f..%6.1f" % (n, *np.ravel(np.column_stack([v.min(0), v.max(0)]))))

bad = 0
ps = samples(servo); k = inside(body, ps)
print("\nservo points inside the support body: %d of %d" % (k.sum(), len(ps))); bad += k.sum()
pc = samples(chassis); pc = pc[(pc[:, 0] > 40) & (np.abs(pc[:, 1]) < 40)]; k = inside(body, pc)
print("chassis wall points inside the support body: %d of %d" % (k.sum(), len(pc))); bad += k.sum()
pb = samples(body); k = inside(servo, pb) | inside(chassis, pb)
print("support body points inside the servo or the chassis: %d of %d" % (k.sum(), len(pb))); bad += k.sum()

pt = samples(thigh); pt = pt[pt[:, 1] > -45]                       # only the top of the thigh can reach the bracket
pl = samples(leg); pbd = samples(body)
print("\nthigh swung about the hip axis (points of one part inside the other; 0 = clear):")
worst = {}
for ang in range(-30, 61, 5):
    tt = rot_hip(thigh, ang); p = rot_hip(pt, ang)
    n1 = inside(body, p).sum(); n2 = inside(leg, p).sum()
    n3 = inside(tt, pbd[(pbd[:, 0] > 54)]).sum() if (pbd[:, 0] > 54).any() else 0
    n4 = inside(tt, pl[pl[:, 0] < XO + 0.5]).sum()
    # the journal itself is meant to sit inside the ring: leave out points within 6.2 mm of the axis
    pj = p[np.hypot(p[:, 1], p[:, 2]) > 6.2]; n2 = inside(leg, pj).sum()
    plj = pl[np.hypot(pl[:, 1], pl[:, 2]) > 6.2]; n4 = inside(tt, plj).sum()
    print("  %+4d deg: thigh in body %d, thigh in leg %d, body in thigh %d, leg in thigh %d" % (ang, n1, n2, n3, n4))
    bad += n1 + n2 + n3 + n4

# clearances that matter, straight from the geometry
tv = samples(thigh); r = np.hypot(tv[:, 1], tv[:, 2])
boss = tv[(tv[:, 0] > 62.2 + TO) & (r < 8)]; print("\njournal on the thigh: radius %.2f mm, from x %.1f to %.1f" % (np.hypot(boss[:, 1], boss[:, 2]).max(), boss[:, 0].min(), boss[:, 0].max()))
lv = samples(leg); rl = np.hypot(lv[:, 1], lv[:, 2]); bore = lv[rl < 6.6]
print("bore in the outer leg: radius %.2f mm, from x %.1f to %.1f" % (np.hypot(bore[:, 1], bore[:, 2]).min(), bore[:, 0].min(), bore[:, 0].max()))
fl = tv[(tv[:, 0] > 60.1 + TO) & (r > 7) & (r < 9.5) & (tv[:, 0] < 62.2 + TO)]
print("flange on the thigh: to x %.1f, radius %.1f; ring face of the outer leg at x %.1f" % (fl[:, 0].max(), np.hypot(fl[:, 1], fl[:, 2]).max(), lv[rl < 14][:, 0].min()))
top = tv[(tv[:, 0] < 60.05 + TO) & (tv[:, 1] > 0)]; print("thigh plate top: radius %.1f mm; arch underside at y %.1f" % (np.hypot(top[:, 1], top[:, 2]).max(), samples(body)[samples(body)[:, 0] > 52][:, 1].min()))
ribs = tv[(tv[:, 0] > 62.1 + TO) & (r > 8)]; print("nearest rib point to the hip axis after the cut: %.1f mm (the ring's point reaches %.1f mm)" % (np.hypot(ribs[:, 1], ribs[:, 2]).min(), rl[lv[:, 0] < 73.9].max() if False else np.hypot(lv[np.abs(lv[:, 1]) < 9.6][:, 1], lv[np.abs(lv[:, 1]) < 9.6][:, 2])[lv[np.abs(lv[:, 1]) < 9.6][:, 1] < 7.9].max()))
# the two M2 x 8 screws from the top: their axes (x 53.5 and 59, z 0) must be free in the tongue and in the arch
for xs in (53.5, 59.0):
    ax_t = np.array([[xs, yy, 0.0] for yy in np.arange(27.7, 30.4, 0.3)]); ax_a = np.array([[xs, yy, 0.0] for yy in np.arange(22.7, 27.4, 0.3)])
    side = np.array([[xs + dx, 29.0, dz] for dx, dz in ((1.1, 0), (-1.1, 0), (0, 1.1), (0, -1.1), (1.35, 0), (-1.35, 0))])
    n_t = inside(leg, ax_t).sum(); n_a = inside(body, ax_a).sum(); n_s = inside(leg, side[:4]).sum(); n_o = inside(leg, side[4:]).sum()
    print("screw at x %.1f: axis points in the tongue's material %d, in the arch's material %d; hole in the tongue clear at 1.1 mm from the axis: %s, material at 1.35 mm: %s"
          % (xs, n_t, n_a, "yes" if n_s == 0 else "NO", "yes" if n_o == 2 else "NO"))
    bad += n_t + n_a + n_s + (2 - n_o)
print("outer leg from x %.2f (the wall is at 46) to x %.2f" % (lv[:, 0].min(), lv[:, 0].max()))
print("\nRESULT: %s" % ("no interference found" if bad == 0 else "%d interfering sample points" % bad))

# ---------------------------------------------------------------- preview picture
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from mpl_toolkits.mplot3d.art3d import Poly3DCollection


def draw(ax, tri, color, alpha=1.0):
    n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]); n /= np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]
    light = np.array([0.4, 0.5, 0.75]); sh = 0.55 + 0.45 * np.abs(n @ light / np.linalg.norm(light))
    base = np.array(matplotlib.colors.to_rgb(color))
    P = tri[:, :, [2, 0, 1]]                                   # plot axes: z (forward), x (out), y (up)
    ax.add_collection3d(Poly3DCollection(P, facecolors=np.clip(base[None, :] * sh[:, None], 0, 1), edgecolors="none", alpha=alpha))


fig = plt.figure(figsize=(20, 8.5))
# plot axes are (z forward, x out, y up): azimuth 40 looks from the front-outside, 140 from the rear-outside
views = [(20, 40, "Assembled, from the front-outside", 0.0), (20, 140, "Assembled, from the rear-outside", 0.0), (20, 40, "Pulled apart along the hip axis", 1.0)]
cm = chassis.mean(1); ch = chassis[(cm[:, 0] > 40.5) & (np.abs(cm[:, 2]) < 32)]      # only the wall next to this hip
th = thigh[thigh.mean(1)[:, 1] > -55]
sv = servo[servo.mean(1)[:, 0] > 40.5]
for i, (el, az, title, ex) in enumerate(views):
    ax = fig.add_subplot(1, 3, i + 1, projection="3d")
    sh = lambda t, d: t + np.array([d, 0, 0])
    draw(ax, ch, "#B4B2A9"); draw(ax, sv, "#5F5E5A"); draw(ax, sh(body, 14 * ex), "#1D9E75"); draw(ax, sh(th, 34 * ex), "#D3D1C7"); draw(ax, sh(leg, 62 * ex), "#EF9F27")
    w = 40 + 30 * ex
    ax.set_xlim(-w, w); ax.set_ylim(60 + 30 * ex - w, 60 + 30 * ex + w); ax.set_zlim(-8 - w, -8 + w)
    ax.set_box_aspect((1, 1, 1)); ax.view_init(elev=el, azim=az); ax.set_axis_off(); ax.set_title(title, fontsize=20)
fig.suptitle("Outer hip support, left hip: body 106-A (green), outer leg 108-%s (orange)" % ARGS.leg_rev + ", thigh 104-D with its pivot boss (light gray), chassis wall and servo (dark)", fontsize=17)
out = os.path.join(HERE, "mockups", "hip_support_preview.png" if ARGS.leg_rev == "A" and TO == 0 else "hip_support_preview_108-%s.png" % ARGS.leg_rev); os.makedirs(os.path.dirname(out), exist_ok=True)
fig.savefig(out, dpi=90, bbox_inches="tight", facecolor="white"); print("preview:", out)
