"""make_revL_masses.py  - writes analysis/revL_masses.m: the sim model brought up to assembly rev L (2026-12-04; a copy of
make_revK_masses.py with the rev L changes: thigh 104-K and shins 105-M (left) / 111-C (right) in carbon-fibre ABS, the
nuts in their pockets, 8 more M2 nuts on the support legs' screws).

  physics_tipover_sim(..., struct(..., 'addMass', revL_masses()))          % instead of revK_masses()

Source: one STL per component of "walker assy revL.SLDASM" in assembly coordinates (cad/renders_revL/stl, written by
cad/export_revL_stls.ps1). The sim keeps its own chassis, servos, boards, battery, holder, drop bracket and "regulator
etc." lump, and its thighs and shins as 104-C / 105-C. This file adds, as point masses at each part's centroid:
  - the new LINKS: + 104-J / 105-J at their own centroids and MINUS the sim's 104-C / 105-C at theirs (so the body ends
    up with the new link's mass and centre; the rotational inertia of the difference is neglected, as for every row);
  - the SUPPORTS 106-C, 107-C, 108-C x 4, 109-C, 110-C;
  - every SCREW, NUT and HORN on the legs and supports (204, 205, 209, 210, 211), each one on the body it is fixed to.
Not added, because the sim already carries them in the chassis: 201 / 202 / 203 (M3, counted with the drop bracket and
the "regulator etc." lump), 207 / 208 (the boards' M2.5 screws and nuts, in that lump).
Printed ABS: volume x 1040 kg/m3 x the sim's fill factors (0.85 thigh and supports, 0.70 shin). The LINKS (104, 105, 111)
in ABS-CF: 1100 kg/m3 (Inland ABS-CF; the seller gives no density, 1.08..1.13 is typical: ASSUMED, weigh a print), same fill
factors. Steel 7850, nylon horn 1150.
The screw models are plain cylinders, so each screw's mass is good to perhaps 20 %.
Bodies: 1 torso, 2 / 3 thigh L / R, 4 / 5 shin L / R.  Positions: mm from the hip axis at the midline in the CAD pose,
x sideways (left +), y up, z forward.  --no-hardware leaves the screws, nuts and horns out (to compare run times).
"""
import glob
import os
import re
import struct
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
STLDIR = HERE / "cad" / "renders_revL" / "stl"
H0 = np.array([687.9, 910.61, 1303.13])               # the sim's hip point (physics_tipover_sim buildModel)
ABS = 1040e-6                                         # g per mm3, solid
CF = 1100e-6                                          # ABS-CF, solid (assumed)
STEEL, NYLON = 7850e-6, 1150e-6
HW = "--no-hardware" not in sys.argv
# the sim's own links (physics_tipover_sim buildModel: mTh = 19.52 cm3 x 0.85, mSh = 61.37 cm3 x 0.70; centres from a run's summary)
OLD = {2: (19.52e3 * ABS * 0.85, [745.9, 861.5, 1301.8]), 3: (19.52e3 * ABS * 0.85, [629.8, 861.5, 1301.8]),
       4: (61.37e3 * ABS * 0.70, [726.0, 734.3, 1299.7]), 5: (61.37e3 * ABS * 0.70, [649.8, 734.3, 1299.7])}


def props(path):
    b = open(path, "rb").read(); n = struct.unpack("<I", b[80:84])[0]
    t = np.frombuffer(b, dtype=np.dtype([("n", "<f4", 3), ("v", "<f4", (3, 3)), ("a", "<u2")]), count=n, offset=84)["v"].astype(float)
    v = np.einsum("ij,ij->i", t[:, 0], np.cross(t[:, 1], t[:, 2])) / 6.0
    return abs(v.sum()), (v[:, None] * (t[:, 0] + t[:, 1] + t[:, 2]) / 4.0).sum(0) / v.sum()


def leg_body(c):
    """which body a part at c (hip coordinates) is fixed to: the rule of build_revJ_hip_support.ps1's lock mates"""
    side = 0 if c[0] > 0 else 1                        # left / right
    if c[1] > -45:                                     # hip: tongue and tab screws on the torso, horn parts on the thigh
        return 1 if (c[1] > 20 or abs(c[0]) < 54) else (2, 3)[side]
    if c[2] > 15 or abs(c[0]) > 49.5:                  # knee: tongue and tab screws and nuts on the thigh
        return (2, 3)[side]
    return (4, 5)[side]                                # knee: the horn and its screws on the shin


rows = []; seen = {}
files = sorted(glob.glob(str(STLDIR / "asm - *.STL")))
if len(files) != 94:
    raise SystemExit(f"expected 94 component STLs in {STLDIR}, found {len(files)}: run cad/export_revL_stls.ps1")
for f in files:
    nm = os.path.basename(f)[6:-4]; num = nm[:3]
    vol, c = props(f); c = c - H0; side = 0 if c[0] > 0 else 1
    if num == "104":
        b = (2, 3)[side]; rows.append((b, vol * CF * 0.85, *c, f"{nm}: {vol / 1e3:.2f} cm3 x 0.85, ABS-CF"))
        m0, c0 = OLD[b]; rows.append((b, -m0, *(np.array(c0) - H0), "less the sim's own thigh (104-C, 19.52 cm3 x 0.85)"))
    elif num in ("105", "111"):
        b = (4, 5)[side]; rows.append((b, vol * CF * 0.70, *c, f"{nm}: {vol / 1e3:.2f} cm3 x 0.70, ABS-CF"))
        m0, c0 = OLD[b]; rows.append((b, -m0, *(np.array(c0) - H0), "less the sim's own shin (105-C, 61.37 cm3 x 0.70)"))
    elif num in ("106", "107"):
        rows.append((1, vol * ABS * 0.85, *c, f"{nm}: {vol / 1e3:.2f} cm3"))
    elif num == "108":
        rows.append((1 if c[1] > -45 else (2, 3)[side], vol * ABS * 0.85, *c, f"{nm}: {vol / 1e3:.2f} cm3"))
    elif num in ("109", "110"):
        rows.append(((2, 3)[side], vol * ABS * 0.85, *c, f"{nm}: {vol / 1e3:.2f} cm3"))
    elif HW and num in ("204", "205", "206", "209", "211"):
        rows.append((leg_body(c), vol * STEEL, *c, nm))
    elif HW and num == "210":
        rows.append((leg_body(c), vol * NYLON, *c, nm + " (nylon)"))
    else:
        seen[num if re.match(r"^\d{3}$", num) else nm.split(" ")[0]] = seen.get(num if re.match(r"^\d{3}$", num) else nm.split(" ")[0], 0) + 1

tot = {b: sum(r[1] for r in rows if r[0] == b) for b in range(1, 6)}
hw = {}
for r in rows:
    k = r[5][:5]
    if k[:3] in ("204", "205", "206", "209", "210", "211"):
        hw.setdefault(k, []).append(r[1])
out = ["function A = revL_masses()",
       "% REVL_MASSES  the sim model brought up to assembly rev L, as point masses for physics_tipover_sim (option 'addMass').",
       "% Written by make_revL_masses.py from the rev L assembly's component STLs; do not edit by hand.",
       "% New links (104-K, 105-M, 111-C in ABS-CF 1.10 g/cm3, assumed; the sim's own 104-C / 105-C are taken off with negative rows), the supports, and "
       + ("every screw, nut and horn on the legs and supports." if HW else "NO screws, nuts or horns (--no-hardware)."),
       "% Rows: [body, mass g, x, y, z mm]; body 1 torso, 2 / 3 thigh L / R, 4 / 5 shin L / R; position from the hip axis at the",
       "% midline in the CAD pose (x sideways, left +; y up; z forward).",
       "%% Net added mass: torso %.1f g, thigh L %.1f, thigh R %.1f, shin L %.1f, shin R %.1f; total %.1f g (%d rows)."
       % (tot[1], tot[2], tot[3], tot[4], tot[5], sum(tot.values()), len(rows)),
       "A = ["]
for r in rows:
    out.append("  %d %8.3f %7.1f %7.1f %6.1f   %% %s" % r)
out += ["];", "end", ""]
name = "revL_masses.m" if HW else "revL_masses_nohw.m"
if not HW:
    out[0] = "function A = revL_masses_nohw()"
(HERE / name).write_text("\n".join(out), encoding="utf-8")
print(out[7])
for k in sorted(hw):
    print(f"  {k}: {len(hw[k])} pieces, {np.mean(hw[k]):.2f} g each, {sum(hw[k]):.1f} g in all")
print("  bodies of the hardware:", {b: round(sum(r[1] for r in rows if r[0] == b and r[5][:3] in ('204', '205', '206', '209', '210', '211')), 1) for b in range(1, 6)})
print("  not added (already in the sim's chassis):", seen)
print("  written:", name)
