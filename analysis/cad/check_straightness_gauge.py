"""check_straightness_gauge.py - fit check of 114-A (leg straightness gauge) against the assembly's component STLs.
Usage: python check_straightness_gauge.py [renders_revL|renders_revK]
Puts the gauge on the outside of each leg (pin on the hip axis, plate's robot-side face 3 mm outside the end of the thigh's
journal). The assembly's legs are in a pose and not straight, so each leg is first made straight: the thigh's and the
shin's angle are measured from the centre line of their 14 mm necks, the thigh group is turned back about the hip axis and
the shin group about the knee axis. Leg parts are moved out so that the journal ends at x 76 as on the robot (rev K
model: 74; rev L: 76 already). The script reports for every component near it the number of surface
sample points inside the gauge and the smallest distance to the gauge. Then turns the chassis (hip) and the shin (knee)
by +-3 deg and repeats for the parts the gauge reads. Hip coordinates: x out from the midline, y up, z forward (mm)."""
import sys, glob, os, struct, numpy as np
from scipy.spatial import cKDTree
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(os.path.dirname(HERE))
SET = sys.argv[1] if len(sys.argv) > 1 else 'renders_revL'
MID, HY, HZ = 687.9, 910.61, 1303.13          # assembly coordinates of the midline and the hip axis
XJ = 76.0                                     # end of the thigh's journal on the robot (108-B note)
XPLATE = XJ + 3.0                             # gauge: part Y = XPLATE - x
def cut(t, axis, c):
    pts = []
    for a, b in ((0, 1), (1, 2), (2, 0)):
        p, q = t[:, a], t[:, b]; d = q[:, axis] - p[:, axis]; m = ((p[:, axis] - c) * (q[:, axis] - c) <= 0) & (np.abs(d) > 1e-9)
        s = (c - p[m, axis]) / d[m]; pts.append(p[m] + (q[m] - p[m]) * s[:, None])
    return np.vstack(pts)
def neck(t, us):                              # centre z and width of the part at each u (= -y)
    r = []
    for u in us:
        p = cut(t, 1, -u + 0.01); r.append((u, (p[:, 2].min() + p[:, 2].max()) / 2, p[:, 2].max() - p[:, 2].min()))
    return np.array(r)
rng = np.random.default_rng(1)
def load(p):
    b = open(p, 'rb').read(); n = struct.unpack('<I', b[80:84])[0]
    return np.frombuffer(b, dtype=np.dtype([('n', '<f4', 3), ('v', '<f4', (3, 3)), ('a', '<u2')]), count=n, offset=84)['v'].astype(float)
def sample(t, step=0.5):
    a = 0.5 * np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1)
    n = np.maximum(1, np.ceil(a / step ** 2).astype(int)); i = np.repeat(np.arange(len(t)), n)
    r = rng.random((len(i), 2)); s = np.sqrt(r[:, 0]); w = np.c_[1 - s, s * (1 - r[:, 1]), s * r[:, 1]]
    return np.vstack([(t[i] * w[:, :, None]).sum(1), t.reshape(-1, 3)])
g = load(os.path.join(ROOT, 'STL for printing', '114-A leg straightness gauge (print 1).STL'))   # part frame X=u, Y, Z=v
gp = sample(g, 0.4); tree = cKDTree(gp)
def inside(p):
    """ray along +Y through the gauge's triangles (part frame); odd number of crossings = inside"""
    out = np.zeros(len(p), bool)
    a, b, c = g[:, 0], g[:, 1], g[:, 2]
    for k in range(0, len(p), 4000):
        q = p[k:k + 4000][:, None, :]
        def e(u, v): return (v[None, :, 0] - u[None, :, 0]) * (q[..., 2] - u[None, :, 2]) - (v[None, :, 2] - u[None, :, 2]) * (q[..., 0] - u[None, :, 0])
        e0, e1, e2 = e(a, b), e(b, c), e(c, a)
        hit = ((e0 > 0) & (e1 > 0) & (e2 > 0)) | ((e0 < 0) & (e1 < 0) & (e2 < 0))
        den = e0 + e1 + e2; den[den == 0] = 1
        y = (e1 * a[None, :, 1] + e2 * b[None, :, 1] + e0 * c[None, :, 1]) / den
        out[k:k + 4000] = (hit & (y > q[..., 1])).sum(1) % 2 == 1
    return out
def to_gauge(h):                              # hip coordinates -> gauge part frame
    return np.c_[-h[:, 1], XPLATE - h[:, 0], h[:, 2]]
def rot(h, deg, yc):                          # turn about the x axis through (y = yc, z = 0)
    t = np.radians(deg); y = h[:, 1] - yc; z = h[:, 2]
    return np.c_[h[:, 0], yc + y * np.cos(t) - z * np.sin(t), y * np.sin(t) + z * np.cos(t)]
def report(name, h):
    p = to_gauge(h); p = p[(p[:, 0] > -30) & (p[:, 0] < 180) & (np.abs(p[:, 2]) < 60) & (p[:, 1] > -20) & (p[:, 1] < 45)]
    if not len(p): return None
    d, _ = tree.query(p); n = 0
    if (d < 3).any():
        q = p[d < 3]; q = q[inside(q)]
        seat = (np.abs(q[:, 1] - 3.0) < 0.01) & (np.hypot(q[:, 0], q[:, 2]) < 5.6)     # the journal's end on the boss: the intended contact
        if seat.any(): print('      (%d points on the boss seat: the journal end resting on it, as designed)' % seat.sum())
        q = q[~seat]; n = len(q)
        if n: print('      inside points: u %.1f..%.1f, height %.2f..%.2f, v %.2f..%.2f, radius from the pin axis %.2f..%.2f'
                    % (q[:, 0].min(), q[:, 0].max(), q[:, 1].min(), q[:, 1].max(), q[:, 2].min(), q[:, 2].max(), np.hypot(q[:, 0], q[:, 2]).min(), np.hypot(q[:, 0], q[:, 2]).max()))
    return n, d.min()
files = sorted(glob.glob(os.path.join(HERE, SET, 'stl', '*.STL')))
print(SET, len(files), 'components; gauge', len(g), 'triangles')
for side, sx in (('LEFT', 1.0), ('RIGHT', -1.0)):
    print('== %s leg' % side)
    parts = {}; raw = {}
    for f in files:
        nm = os.path.basename(f)[6:-4]
        t = load(f); c = t.reshape(-1, 3).mean(0) - [MID, HY, HZ]; c[0] *= sx
        if c[0] < 20 and not nm.startswith(('101', '10' + '6', '107')): continue
        t = t - [MID, HY, HZ]; t[..., 0] *= sx; raw[nm] = t
        h = sample(t)
        grp = 'chassis'
        if c[1] < -45 or nm.startswith(('104', '105', '111', '109', '110')): grp = 'shin' if (c[1] < -125 or nm.startswith(('105', '111'))) else 'thigh'
        if nm.startswith('108'): grp = 'chassis'
        parts[nm] = (grp, h)
    th = [raw[n] for n in raw if n.startswith('104')][0]; shn = [raw[n] for n in raw if n.startswith(('105', '111'))][0]
    nt = neck(th, range(30, 56, 4)); at = np.degrees(np.arctan(np.polyfit(nt[:, 0], nt[:, 1], 1)[0])); out = XJ - th[..., 0].max()
    K = np.array([-100 * np.cos(np.radians(at)), 100 * np.sin(np.radians(at))])
    ns = neck(shn, range(134, 158, 4)); ps = np.polyfit(ns[:, 0], ns[:, 1], 1); a_s = np.degrees(np.arctan(ps[0]))
    print('  model pose: thigh %+.2f deg (neck %.2f mm wide, line passes %+.2f mm from the hip axis), shin %+.2f deg (neck %.2f mm, line passes %+.2f mm from the knee axis); leg moved out %.1f mm'
          % (at, nt[:, 2].mean(), np.polyval(np.polyfit(nt[:, 0], nt[:, 1], 1), 0), a_s, ns[:, 2].mean(), np.polyval(ps, -K[0]) - K[1], out))
    for nm, (grp, h) in list(parts.items()):
        if grp == 'thigh': h = rot(h, at, 0.0)
        elif grp == 'shin':
            h = h - [0, K[0], K[1]]; h = rot(h, a_s, 0.0); h = h + [0, -100.0, 0]
        if grp != 'chassis': h[:, 0] += out
        parts[nm] = (grp, h)
    for nm in (n for n in parts if n.startswith(('104', '105', '111'))):
        t2 = parts[nm][1]; u = -t2[:, 1]
        for lo, hi in ((30, 56), (134, 158)):
            m = (u > lo) & (u < hi)
            if m.sum() > 500 and nm.startswith('104') == (lo == 30): print('  straightened %s: neck z %+.2f..%+.2f' % (nm[:5], t2[m, 2].min(), t2[m, 2].max()))
    for nm, (grp, h) in parts.items():
        r = report(nm, h)
        if r and (r[0] or r[1] < 3.0): print('  %-52s %-7s inside %5d  nearest %.2f mm%s' % (nm[:52], grp, r[0], r[1], '   <-- COLLISION' if r[0] else ''))
    for deg in (-3, 3):
        for nm, (grp, h) in parts.items():
            if grp == 'chassis' and nm.startswith('101'): r = report(nm, rot(h, deg, 0.0)); what = 'hip %+d deg' % deg
            elif grp == 'shin': r = report(nm, rot(h, deg, -100.0)); what = 'knee %+d deg' % deg
            else: continue
            if r: print('  %-12s %-39s inside %5d  nearest %.2f mm%s' % (what, nm[:39], r[0], r[1], '   <-- COLLISION' if r[0] else ''))
