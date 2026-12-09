"""make_asbuilt_asm.py: the robot as built (rev L, the robot at the Expo), as one STL per component in assembly
coordinates (fab/stl_asbuilt). = cad/renders_revL/stl (walker assy revL.SLDASM) with the one part that differs on the
robot put in place: support legs 108-D for the four 108-C. (Until 2026-12-08 this built rev K with shins 105-L / 111-B;
that version is in git.)
Each new part (part coordinates, fab/stl/<no>.STL) is placed by the axis-aligned rotation + translation that lays it
on the old component (legs straight down in the assembly), chosen by the smallest mean nearest-vertex distance."""
import os, sys, shutil, itertools, struct
import numpy as np
from scipy.spatial import cKDTree
here = os.path.dirname(os.path.abspath(__file__)); src = os.path.join(here, '..', 'renders_revL', 'stl'); dst = os.path.join(here, 'stl_asbuilt')

def read(p):
    b = open(p, 'rb').read(); n = struct.unpack('<I', b[80:84])[0]
    a = np.frombuffer(b, dtype=np.dtype([('n', '<f4', 3), ('v', '<f4', (3, 3)), ('a', '<u2')]), count=n, offset=84)
    return a['v'].astype(float)
def write(p, V):
    n = np.cross(V[:, 1] - V[:, 0], V[:, 2] - V[:, 0]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    a = np.zeros(len(V), dtype=np.dtype([('n', '<f4', 3), ('v', '<f4', (3, 3)), ('a', '<u2')])); a['n'] = n; a['v'] = V
    open(p, 'wb').write(b'as-built'.ljust(80, b' ') + struct.pack('<I', len(V)) + a.tobytes())
def rots():
    R = []
    for perm in itertools.permutations(range(3)):
        for s in itertools.product([1, -1], repeat=3):
            M = np.zeros((3, 3)); 
            for i in range(3): M[i, perm[i]] = s[i]
            if np.linalg.det(M) > 0: R.append(M)
    return R
def place(new, old):
    P = new.reshape(-1, 3); Q = old.reshape(-1, 3); tree = cKDTree(Q); best = None
    for R in rots():
        Pr = P @ R.T
        if np.abs(np.sort(np.ptp(Pr, 0)) - np.sort(np.ptp(Q, 0))).max() > 3 and False: continue
        t0 = (Q.min(0) + Q.max(0)) / 2 - (Pr.min(0) + Pr.max(0)) / 2
        if np.abs(np.ptp(Pr, 0) - np.ptp(Q, 0)).max() > 9: continue
        t = t0
        for _ in range(30):                       # translation-only refinement on the vertices that already agree
            d, j = tree.query(Pr + t); m = d < np.percentile(d, 60) + 1e-9
            t = t + (Q[j[m]] - (Pr[m] + t)).mean(0)
        d, _ = tree.query(Pr + t); sc = np.median(d)
        if best is None or sc < best[0]: best = (sc, R, t, np.percentile(d, 90), d.max())
    sc, R, t, p90, mx = best
    return (new.reshape(-1, 3) @ R.T + t).reshape(-1, 3, 3), sc, p90, mx

os.makedirs(dst, exist_ok=True)
for f in os.listdir(dst): os.remove(os.path.join(dst, f))
cx = 687.86
for f in sorted(os.listdir(src)):
    if not f.lower().endswith('.stl'): continue
    old = None; new = None
    if '108-C' in f:
        old = read(os.path.join(src, f)); k = '108-D'; name = f.replace('108-C support leg round ring', '108-D support leg')
    if old is None: shutil.copy(os.path.join(src, f), os.path.join(dst, f)); continue
    V, sc, p90, mx = place(read(os.path.join(here, 'stl', k + '.STL')), old)
    write(os.path.join(dst, name), V)
    print(f"{f} -> {name}: median {sc:.3f} mm, 90% {p90:.3f}, max {mx:.2f} mm (the moved tab / holes)")
print(len(os.listdir(dst)), 'files in', dst)
