"""geom_summary.py <geometry json> [part]: bbox, volume, and cylinders (r, axis, centre on the axis plane, extent, hole/boss)
and the larger planar faces of each part, for dimensioning the fabrication drawings by hand."""
import json, sys
import numpy as np
G = json.loads(open(sys.argv[1], encoding='utf-8-sig').read().replace('"area":F2', '"area":0'))
only = sys.argv[2] if len(sys.argv) > 2 else None
for k, g in G.items():
    if only and k != only: continue
    b = g['box']; print(f"\n=== {k}  box x[{b[0]:.2f},{b[3]:.2f}] y[{b[1]:.2f},{b[4]:.2f}] z[{b[2]:.2f},{b[5]:.2f}]  vol {g['volume_cm3']:.2f} cm3  cyl {len(g['cyl'])} plane {len(g['plane'])}")
    rows = {}
    for c in g['cyl']:
        ax = np.array(c['ax']); i = int(np.argmax(np.abs(ax)))
        if abs(abs(ax[i]) - 1) > 1e-3: key = ('skew', round(c['r'], 2), tuple(np.round(c['pt'], 1))); ext = c['box']
        else:
            p = np.array(c['pt']); o = [j for j in range(3) if j != i]
            key = ('xyz'[i], round(c['r'], 2), round(p[o[0]], 2), round(p[o[1]], 2), c['inner'])
            ext = (c['box'][i], c['box'][i + 3])
        rows.setdefault(key, []).append(ext)
    for key in sorted(rows, key=lambda t: (t[0], -t[1] if isinstance(t[1], float) else 0)):
        if key[0] == 'skew': print('  skew', key[1:], rows[key][0]); continue
        a, r, u, v, inner = key; o = [c for c in 'xyz' if c != a]
        lo = min(e[0] for e in rows[key]); hi = max(e[1] for e in rows[key])
        print(f"  axis {a}  D{2*r:6.2f}  at {o[0]}={u:8.2f} {o[1]}={v:8.2f}  {a} {lo:7.2f}..{hi:7.2f}  {'boss/outer' if inner else 'hole'}  ({len(rows[key])} faces)")
    pl = sorted(g["plane"], key=lambda p: -sorted([p["box"][3]-p["box"][0], p["box"][4]-p["box"][1], p["box"][5]-p["box"][2]])[1])[:16]
    for p in pl:
        n = p['n']; bx = p['box']
        print(f"  plane n=({n[0]:+.2f},{n[1]:+.2f},{n[2]:+.2f}) area {p['area']:8.1f}  x[{bx[0]:.1f},{bx[3]:.1f}] y[{bx[1]:.1f},{bx[4]:.1f}] z[{bx[2]:.1f},{bx[5]:.1f}]")
