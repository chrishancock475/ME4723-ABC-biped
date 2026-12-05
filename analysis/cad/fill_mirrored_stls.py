"""fill_mirrored_stls.py <stl dir> <transforms.json>  - the left leg's mirrored components that SolidWorks' per-component STL
export leaves out (2026-12-04, rev L: export_revL_stls.ps1 wrote 91 of 94 files; missing were the components of the team's
MirrorComponent1 feature: the left thigh and the two left servos).

  - a part whose print STL exists (the thigh, 104-K): that STL (part frame, mm) put where the assembly has the component
    (transforms.json from SwTools.ComponentTransformsJson: asm = local . R + pos). Checked first on the right thigh, which
    the export did write: the two must agree to 0.05 mm.
  - the servos (no part STL): the right servo's export reflected through the robot's midplane (x of the chassis origin).
    Good enough for pictures and contact checks; the servos are not in the sim's added masses.
"""
import glob
import json
import os
import struct
import sys

import numpy as np

STLDIR, TF = sys.argv[1], sys.argv[2]
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PRINT = os.path.join(REPO, "STL for printing")


def load(p):
    b = open(p, "rb").read(); n = struct.unpack("<I", b[80:84])[0]
    return np.frombuffer(b, dtype=np.dtype([("n", "<f4", 3), ("v", "<f4", (3, 3)), ("a", "<u2")]), count=n, offset=84)["v"].astype(float)


def save(p, t):
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    rec = np.zeros(len(t), dtype=np.dtype([("n", "<f4", 3), ("v", "<f4", (3, 3)), ("a", "<u2")]))
    rec["n"] = n; rec["v"] = t
    with open(p, "wb") as f:
        f.write(b"fill_mirrored_stls.py".ljust(80, b" ")); f.write(struct.pack("<I", len(t))); f.write(rec.tobytes())


J = {c["name"]: c for c in json.loads(open(TF, encoding="utf-8-sig").read())}
have = {os.path.basename(f)[6:-4] for f in glob.glob(os.path.join(STLDIR, "asm - *.STL"))}
missing = [n for n in J if n not in have]
print("missing from the export:", missing)
mid = J[[n for n in J if n.startswith("101-")][0]]["pos"][0]


def placed(part_stl, name):
    c = J[name]; R = np.array(c["rot"]).reshape(3, 3); p = np.array(c["pos"])
    return load(os.path.join(PRINT, part_stl)) @ R + p


for n in missing:
    out = os.path.join(STLDIR, f"asm - {n}.STL")
    if n.startswith("104-K"):
        stl = "104-K thigh linkage nut wells CF (print 2).STL"
        right = [m for m in J if m.startswith("104-K") and m != n][0]
        chk = placed(stl, right).reshape(-1, 3); exp = load(os.path.join(STLDIR, f"asm - {right}.STL")).reshape(-1, 3)
        d = np.abs(np.r_[chk.min(0) - exp.min(0), chk.max(0) - exp.max(0)]).max()
        print(f"  check on {right}: boxes agree to {d:.3f} mm")
        if d > 0.05:
            raise SystemExit("the transform method does not reproduce the exported right thigh")
        t = placed(stl, n)
    elif n.startswith("ServoMotor"):
        p = np.array(J[n]["pos"]); best = None
        for m in have:
            if m.startswith("ServoMotor"):
                q = np.array(J[m]["pos"]); d = abs((2 * mid - q[0]) - p[0]) + abs(q[1] - p[1]) + abs(q[2] - p[2])
                if best is None or d < best[0]:
                    best = (d, m)
        t = load(os.path.join(STLDIR, f"asm - {best[1]}.STL")).copy(); t[:, :, 0] = 2 * mid - t[:, :, 0]; t = t[:, ::-1]   # reflect, keep the winding
        print(f"  {n}: {best[1]} reflected through x = {mid:.2f} (origins differ by {best[0]:.2f} mm after the reflection)")
    else:
        print(f"  {n}: no rule, left out"); continue
    save(out, t); print("  wrote", os.path.basename(out))
print("files now:", len(glob.glob(os.path.join(STLDIR, "asm - *.STL"))))
