"""material_ratings.py  - printable materials rated for the robot's leg links (2026-12-04).

User: "Look at other 3d printable materials and rate their performance in this application".
Uses the FEA of material_fea.m (results_materials/README.md): in that linear isotropic model the stress in a load case is
the same in every material and the deflection goes as 1/E. So each material's numbers follow from the solved ABS run:
  thigh 104-K, side fall 5W at the knee: 5.87 MPa (99.5th percentile von Mises), 2.44 mm at E 2.0 GPa
  thigh 104-K, one-foot stance 0.2 N m: knee end turned 0.090 deg at E 2.0 GPa
  links per robot (2 thighs + 2 shins): 218.0 g solid at 1.04 g/cm3
Material values: TYPICAL values for printed, 100 % infill parts from manufacturers' data sheets (XY = along the layers,
Z = across them). Nylons are given CONDITIONED (after taking up room moisture), which is how they are in use. ASSUMED,
not measured on our printer. Printer: Bambu Lab H2S (bambulab.com/en-us/h2s/tech-specs, read 2026-12-04): hardened steel
350 C nozzle, 120 C bed, active chamber heating to 65 C; supported: PLA, PETG, TPU, PVA, BVOH, ABS, ASA, PC, PA, PET, PPS,
and carbon / glass fibre PLA, PETG, PA, PET, PC, ABS, ASA, PPA, PPS. Printability scores use that list.
Scores 0..10 per criterion, weighted:
  stiffness 25 % (log E), strength across layers 20 %, heat and creep near the servos 15 % (heat deflection temperature),
  printability on the H2S 15 %, mass 10 %, moisture stability 10 %, cost 5 %.
Writes results_materials/material_ratings.md.     python material_ratings.py
"""
import math
from pathlib import Path

OUT = Path(__file__).resolve().parent / "results_materials" / "material_ratings.md"
S_FALL, D_FALL_ABS, TILT_ABS, M_ABS, E_ABS = 5.87, 2.44, 0.090, 218.0, 2.0
W = {"stiff": .25, "z": .20, "heat": .15, "print": .15, "mass": .10, "moist": .10, "cost": .05}

# name, E GPa, tensile XY MPa, tensile Z MPa, density g/cm3, HDT C (0.45 MPa), moisture 0-10, printability 0-10, cost 0-10,
# nozzle / chamber, note
M = [
    ("PLA", 3.5, 55, 30, 1.24, 55, 8, 10, 10, "200-220 C, open", "stiff and easy, but softens at 55 C and creeps under a standing load; servo cases run warm"),
    ("PLA-CF", 4.5, 45, 22, 1.21, 58, 8, 9, 8, "210-230 C, hardened nozzle", "stiffer PLA, more brittle; same heat and creep problem"),
    ("PETG", 2.0, 45, 30, 1.27, 70, 7, 9, 9, "230-250 C, open", "tough, good layer bond, but as flexible as ABS and heavier"),
    ("PETG-CF", 3.5, 45, 25, 1.25, 75, 7, 8, 8, "240-260 C, hardened nozzle", "stiff as ABS-CF, low warp, heavier, heat limit 75 C"),
    ("ABS", 2.0, 35, 20, 1.04, 90, 8, 7, 9, "240-260 C, enclosure", "light and heat-proof but the most flexible"),
    ("ASA", 2.0, 40, 22, 1.07, 95, 9, 7, 8, "240-260 C, enclosure", "ABS with UV resistance; same stiffness"),
    ("ABS-CF", 3.5, 40, 18, 1.10, 95, 8, 8, 8, "250-290 C, hardened nozzle, enclosure", "rev L's choice: 1.75x ABS stiffness for +6 % mass; weakest between layers"),
    ("ASA-CF", 4.0, 45, 20, 1.12, 100, 9, 8, 7, "250-280 C, hardened nozzle, enclosure", "a slightly stiffer, slightly stronger ABS-CF"),
    ("PC", 2.3, 60, 35, 1.20, 115, 6, 5, 6, "260-300 C, heated chamber", "very tough, heat-proof, warps; needs drying"),
    ("PC-CF", 4.5, 60, 30, 1.20, 125, 6, 5, 5, "260-300 C, hardened nozzle, heated chamber", "stiff and tough; warps, needs drying"),
    ("PC-ABS", 2.2, 45, 30, 1.13, 105, 7, 6, 6, "250-280 C, enclosure", "tougher, hotter ABS; same stiffness"),
    ("PET-CF", 4.0, 55, 30, 1.29, 180, 8, 6, 5, "260-290 C, hardened nozzle, dry it", "stiff, keeps its stiffness in humid air; heavy"),
    ("PA12-CF", 3.8, 65, 35, 1.06, 150, 6, 6, 5, "260-300 C, hardened nozzle, heated chamber, dry it", "nylon that takes up little water: stiff, strong between layers, light"),
    ("PA6-CF", 3.5, 60, 30, 1.17, 120, 3, 5, 5, "270-300 C, hardened nozzle, heated chamber, dry it", "6 GPa dry, about 3.5 once it has taken up moisture"),
    ("PA6-GF", 2.8, 55, 40, 1.30, 130, 3, 5, 6, "270-300 C, hardened nozzle, heated chamber, dry it", "toughest between layers, heavy, softens when humid"),
    ("PPA-CF", 6.0, 85, 35, 1.17, 220, 7, 5, 2, "300-340 C, hardened nozzle, heated chamber, dry it", "high-temperature nylon: much less moisture-sensitive than PA6, very stiff; on the H2S list; dear, needs drying and a hot nozzle"),
    ("PPS-CF", 7.0, 80, 30, 1.30, 250, 10, 4, 1, "310-340 C, hardened nozzle, heated chamber", "stiffest and most stable; brittle, expensive, near the H2S's nozzle limit (on its list)"),
    ("PP-GF", 2.5, 40, 20, 1.03, 110, 10, 2, 6, "220-250 C, special bed", "light and inert; sticks to almost nothing, warps; NOT on the H2S's supported list"),
]
NOT_RATED = [
    ("TPU 95A", "far too flexible for a link (E about 0.03 GPa); good for a grippy sole pad or bumpers"),
    ("PEEK / PEI (ULTEM)", "need a 400 C nozzle and a 90+ C chamber: beyond the H2S"),
    ("POM (acetal)", "slippery and wear-proof, but warps badly and bonds poorly; see the note on bearings"),
]


def clip(v):
    return max(0.0, min(10.0, v))


rows = []
for n, E, sxy, sz, rho, hdt, moist, prt, cost, how, note in M:
    sc = {"stiff": clip(10 * math.log(E / 1.0) / math.log(8.0)), "z": clip(10 * sz / 45), "heat": clip(10 * (hdt - 50) / 100),
          "print": prt, "mass": clip(10 * (1.35 - rho) / 0.35), "moist": moist, "cost": cost}
    tot = sum(W[k] * sc[k] for k in W)
    rows.append(dict(n=n, E=E, sxy=sxy, sz=sz, rho=rho, hdt=hdt, how=how, note=note, sc=sc, tot=tot,
                     dfall=D_FALL_ABS * E_ABS / E, tilt=TILT_ABS * E_ABS / E, fos=sz / S_FALL, mass=M_ABS * rho / 1.04))
rows.sort(key=lambda r: -r["tot"])

L = ["# Printable materials rated for the leg links (2026-12-04)", "",
     "Made by `analysis/material_ratings.py`. The numbers come from the FEA in `README.md`, scaled per material: in that "
     "linear model the stress is the same in every material and the deflection goes as 1/E.",
     "",
     "**Material values** are typical data-sheet values for printed, 100 % infill parts (XY along the layers, Z across "
     "them); nylons are taken as conditioned (after taking up room moisture), which is how they are in use. They are "
     "assumed, not measured on our printer. The printer is a Bambu Lab H2S (checked on Bambu's spec page, 2026-12-04): "
     "hardened steel nozzle to 350 °C, bed to 120 °C, active chamber heating to 65 °C. It officially supports PLA, PETG, TPU, "
     "ABS, ASA, PC, PA, PET, PPS and their carbon / glass fibre grades, plus PPA-CF. PP is not on the list.", "",
     "**Scoring:** each criterion gets 0–10, weighted as follows.",
     "",
     "| Criterion | Weight |", "|---|---|",
     "| Stiffness | 25 % |", "| Strength across layers | 20 % |", "| Heat and creep near the servos | 15 % |",
     "| Printability on the H2S | 15 % |", "| Mass | 10 % |", "| Moisture stability | 10 % |", "| Cost | 5 % |", "",
     "## Ranking", "",
     "| Rank | Material | Score /10 | E [GPa] | Thigh side fall: deflection | Same: safety factor across layers | Stance: knee-end tilt | 4 links, solid | Heat deflection | Needs |",
     "|---|---|---|---|---|---|---|---|---|---|"]
for i, r in enumerate(rows, 1):
    L.append(f"| {i} | **{r['n']}** | {r['tot']:.1f} | {r['E']:.1f} | {r['dfall']:.2f} mm | {r['fos']:.1f} | {r['tilt']:.3f}° | {r['mass']:.0f} g | {r['hdt']} °C | {r['how']} |")
L += ["", "## Notes per material", ""]
for r in rows:
    L.append(f"- **{r['n']}** ({r['tot']:.1f}): {r['note']}.")
L += ["", "Not rated:", ""] + [f"- **{n}**: {t}." for n, t in NOT_RATED]
L += ["", "## Scores per criterion", "",
      "| Material | Stiffness | Z strength | Heat | Print | Mass | Moisture | Cost |", "|---|---|---|---|---|---|---|---|"]
for r in rows:
    s = r["sc"]
    L.append(f"| {r['n']} | {s['stiff']:.1f} | {s['z']:.1f} | {s['heat']:.1f} | {s['print']} | {s['mass']:.1f} | {s['moist']} | {s['cost']} |")
OUT.write_text("\n".join(L) + "\n", encoding="utf-8")
for i, r in enumerate(rows, 1):
    print(f"{i:2d} {r['n']:8s} {r['tot']:4.1f}  E {r['E']:.1f}  fall {r['dfall']:.2f} mm  FoS-Z {r['fos']:.1f}  tilt {r['tilt']:.3f}  mass {r['mass']:.0f} g  HDT {r['hdt']}")
print("written", OUT)
