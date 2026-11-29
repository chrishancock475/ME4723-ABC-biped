"""make_support_masses.py  - writes analysis/support_masses.m: the hip and knee supports as point masses for the physics sim.

  physics_tipover_sim(..., struct(..., 'addMass', support_masses()))

Each new printed part of the trial assembly "walker assy revJ hip support" (cad/renders_revJ/stl_supports, from
cad/export_support_stls.ps1, in assembly coordinates) becomes one point mass at its centroid: volume x 1040 kg/m3 x 0.85
(printed ABS, the factor the sim uses for the thighs). The thighs and shins themselves stay as the sim has them
(104-C / 105-C shapes), so the boss of 104-D and the boss less the shoulder reliefs of 105-E are added as point masses at
the joint axes, and the new screws as 0.3 g each. Bodies: 1 torso, 2 / 3 thigh L / R, 4 / 5 shin L / R.
Positions: mm from the hip axis at the midline, CAD pose, x sideways (left +), y up, z forward.
"""
import glob
import os
import re
import struct
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
STLDIR = HERE / "cad" / "renders_revJ" / "stl_supports"
H0 = np.array([687.9, 910.61, 1303.13])               # the sim's hip point (physics_tipover_sim buildModel)
RHO = 1040e-9 * 0.85 * 1e3                            # g per mm3


def props(path):
    b = open(path, "rb").read(); n = struct.unpack("<I", b[80:84])[0]
    t = np.frombuffer(b, dtype=np.dtype([("n", "<f4", 3), ("v", "<f4", (3, 3)), ("a", "<u2")]), count=n, offset=84)["v"].astype(float)
    v = np.einsum("ij,ij->i", t[:, 0], np.cross(t[:, 1], t[:, 2])) / 6.0
    return abs(v.sum()), (v[:, None] * (t[:, 0] + t[:, 1] + t[:, 2]) / 4.0).sum(0) / v.sum()


rows = []
for f in sorted(glob.glob(str(STLDIR / "asm - *.STL"))):
    nm = os.path.basename(f)[6:-4]
    if not re.match(r"^(106|107|108|109|110)-", nm):
        continue
    vol, c = props(f); c = c - H0
    side = 2 if c[0] > 0 else 3
    body = 1 if c[1] > -45 else side                   # hip parts ride on the torso, knee parts on the thigh
    rows.append((body, vol * RHO, c[0], c[1], c[2], f"{nm}: {vol / 1e3:.2f} cm3"))
if len(rows) != 8:
    raise SystemExit(f"expected 8 support parts in {STLDIR}, found {len(rows)}: run cad/export_support_stls.ps1")
K = np.array([0.0, -100.0, -2.77])                     # knee in the CAD pose
for s, bt, bs in ((1, 2, 4), (-1, 3, 5)):
    rows.append((bt, 1.19e3 * RHO, s * 69.0, 0.0, 0.0, "104-D boss (104-D less 104-C, 1.19 cm3) on the hip axis"))
    rows.append((bs, 1.25e3 * 1040e-9 * 0.70 * 1e3, s * 33.0, K[1], K[2], "105-E boss less shoulder reliefs (1.25 cm3, shin infill 0.70) on the knee axis"))
    rows.append((1, 0.6, s * 56.0, 28.0, 0.0, "2 x M2x8 in the hip tongue"))
    rows.append((bt, 0.6, s * 49.0, K[1], K[2] + 28.0, "2 x M2x8 in the knee tongue"))
    rows.append((bt, 0.2, s * 52.0, K[1] + 5.0, K[2], "2 x M2x12 in place of M2x10 at the knee tabs (the extra length)"))
tot = {b: sum(r[1] for r in rows if r[0] == b) for b in range(1, 6)}
out = ["function A = support_masses()",
       "% SUPPORT_MASSES  the hip and knee supports as point masses for physics_tipover_sim (option 'addMass').",
       "% Written by make_support_masses.py from the trial assembly's part STLs; do not edit by hand.",
       "% Rows: [body, mass g, x, y, z mm]; body 1 torso, 2 / 3 thigh L / R, 4 / 5 shin L / R; position from the hip axis at the",
       "% midline in the CAD pose (x sideways, left +; y up; z forward).",
       "%% Added mass: torso %.1f g, thigh L %.1f, thigh R %.1f, shin L %.1f, shin R %.1f; total %.1f g." % (tot[1], tot[2], tot[3], tot[4], tot[5], sum(tot.values())),
       "A = ["]
for r in rows:
    out.append("  %d %7.2f %7.1f %7.1f %6.1f   %% %s" % r)
out += ["];", "end", ""]
(HERE / "support_masses.m").write_text("\n".join(out), encoding="utf-8")
print("\n".join(out))
