# Leg links in four printed materials: load and deformation (2026-12-04)

User: "run structural load and deformation tests to compare the performance of abs, pla, and chopped fiber abs, and chopped fiber nylon."

Script: `analysis/material_fea.m`, the team's voxel FEA from `voxel_fea.m`. SolidWorks Simulation is not licensed on this PC.
- **Mesh:** the print STL is filled with cubic voxels, which become 8-node hex elements: 0.8 mm for the thigh, 1.0 mm for the shin.
- **Model:** linear-elastic and isotropic.
- **Fixture:** the servo horn disc (r ≤ 8 mm) at the link's upper hub. The support legs (108) are not modelled, so these are the deflections with the servo as the only support: an upper bound.
- **Parts:** rev L thigh 104-K and left shin 105-M.
- **Load:** robot weight W = 4.74 N (0.483 kg, `model_revL`).

Raw output:
- `thigh_run.txt`: the thigh, all five material cases.
- `material_fea_results_2.txt`: the shin. MATLAB stopped after ABS-CF case B (exit 0x8f, memory); the rest of the shin table is scaled, see "How the rows were filled".

## Material values used

These are typical values for printed, 100 % infill specimens: typical datasheet values, **assumed, not measured on our printer**. "Z" is the strength across layers, which is where printed parts usually fail.

| Material | E [GPa] | Tensile XY [MPa] | Tensile Z [MPa] | Density [g/cm³] | Heat deflection [°C] |
|---|---|---|---|---|---|
| ABS | 2.0 | 35 | 20 | 1.04 | ~90 |
| PLA | 3.5 | 55 | 30 | 1.24 | ~55 |
| ABS-CF (Inland) | 3.5 | 40 | 18 | 1.10 | ~95 |
| PA-CF (nylon CF), dry | 6.0 | 90 | 40 | 1.17 | ~150 |
| PA-CF, humid (conditioned) | 3.5 | 60 | 30 | 1.17 | ~120 |

## Load cases

**Thigh 104-K** (loads go in through the two knee-servo screws):
- **A, one-foot stance:** 0.2 N m sideways, the moment of the measured 7° lean.
- **B, footfall:** 2W sideways.
- **C, knee servo stall:** 1.5 × stall torque, 0.41 N m.
- **D, side fall:** 5W sideways, treated as a static load.

**Shin 105-M:**
- **A, one-foot stance:** W on the inward tab.
- **B, footfall:** 2W on the tab.
- **C, fall straight down through the sole:** 3W.
- **D, side fall:** 5W on the tab.

## Results

Deformation is the largest displacement. Stress is the 99.5th-percentile von Mises: voxel corners inflate the single highest value. The safety factor is strength ÷ stress, given along and across layers.

### Thigh 104-K

Stress is the same in every material: A 0.52 MPa, B 2.14 MPa, C 1.32 MPa, D 5.87 MPa.

| Material | A: disp (knee tilt) | B: disp (tilt) | C: disp | D: disp (tilt) | D: safety factor XY / Z | Solid mass |
|---|---|---|---|---|---|---|
| ABS | 0.22 mm (0.09°) | 0.89 mm (0.38°) | 0.45 mm | 2.44 mm (1.05°) | 6.0 / 3.4 | 34.7 g |
| PLA | 0.12 mm (0.05°) | 0.51 mm (0.22°) | 0.26 mm | 1.39 mm (0.60°) | 9.4 / 5.1 | 41.3 g |
| ABS-CF | 0.12 mm (0.05°) | 0.51 mm (0.22°) | 0.26 mm | 1.39 mm (0.60°) | 6.8 / 3.1 | 36.7 g |
| PA-CF, dry | 0.07 mm (0.03°) | 0.30 mm (0.13°) | 0.15 mm | 0.81 mm (0.35°) | 15.4 / 6.8 | 39.0 g |
| PA-CF, humid | 0.12 mm (0.05°) | 0.51 mm (0.22°) | 0.26 mm | 1.39 mm (0.60°) | 10.3 / 5.1 | 39.0 g |

### Shin 105-M

Stress is the same in every material: A 0.67 MPa, B 1.33 MPa, C 0.22 MPa, D 3.33 MPa.

| Material | A: disp | B: disp | C: disp | D: disp | D: safety factor XY / Z | Solid mass |
|---|---|---|---|---|---|---|
| ABS | 0.44 mm | 0.88 mm | 0.05 mm | 2.20 mm | 10.5 / 6.0 | 74.3 g |
| PLA | 0.25 mm | 0.50 mm | 0.03 mm | 1.25 mm | 16.5 / 9.0 | 88.6 g |
| ABS-CF | 0.25 mm | 0.50 mm | 0.03 mm* | 1.25 mm* | 12.0 / 5.4* | 78.6 g |
| PA-CF, dry | 0.15 mm* | 0.29 mm* | 0.02 mm* | 0.73 mm* | 27 / 12.0* | 83.5 g |
| PA-CF, humid | 0.25 mm* | 0.50 mm* | 0.03 mm* | 1.25 mm* | 18 / 9.0* | 83.5 g |

\* Filled by scaling, not solved.

### How the rows were filled

In this linear isotropic model the stress does not depend on the material, and deformation is proportional to 1/E. Poisson's ratio changes the result by less than 1 %. The thigh's five solved materials show both:
- the stresses agree to 0.01 MPa;
- PLA, ABS-CF and humid PA-CF, which all have E 3.5 GPa, give the same deflections to 0.003 mm.

So the shin rows MATLAB did not reach are:
- the solved PLA row for ABS-CF (cases C and D) and for humid PA-CF;
- the solved ABS row × 2.0/6.0 for dry PA-CF.

## What it means

1. **No material makes the links the weak point.** Even ABS keeps a safety factor of 3.4 across layers in a 5W side fall on the thigh, and the everyday loads (A to C) are 15 to 160 × below strength.
   - What breaks first on a printed robot is usually a layer line at a sharp corner or a screw boss. A voxel model only shows these roughly.
2. **The material does not fix the one-foot lean.** In the stance case the thigh's knee end turns 0.09° in ABS and 0.03° in dry nylon-CF. The robot leans 7°, so the lean is play in the servo, horn and ring fits, not bending of the links.
3. **Stiffness:** dry PA-CF is stiffest. PLA, ABS-CF and humid PA-CF are 1.75 × stiffer than ABS, which is the most flexible.
4. **Strength across layers:** dry PA-CF > PLA = humid PA-CF > ABS > ABS-CF. Chopped fibre makes ABS stiffer but not stronger between layers: the fibres lie along the layers.
5. **Mass per robot** (two thighs and two shins, solid): ABS 218 g, ABS-CF 231 g (+6 %), PA-CF 245 g (+12 %), PLA 260 g (+19 %).
6. **Not in the numbers:**
   - **PLA:** softens near 55 °C and creeps under a standing load, and the servo cases run warm. PLA is a poor choice next to the servos.
   - **PA-CF:** absorbs water. It is only "dry" straight off a dried spool, and humid nylon is about as stiff as ABS-CF. It needs about 260–300 °C, an enclosure and a hardened nozzle.
   - **ABS-CF:** prints like ABS (250–290 °C, 60 °C plate) with a hardened nozzle, and has the lowest warp of the ABS family.

**Pick:** ABS-CF is the sensible choice for this robot, as chosen for rev L. It is nearly twice as stiff as ABS for 6 % more mass, prints like ABS, and keeps its stiffness when warm or humid. Nylon-CF is the stiffest and strongest only if it is printed and kept dry. In every case the gain is in sideways deflection under falls (2.4 mm → 1.4 mm on the thigh), not in the stance lean.

## Limits

- Typical material values, not measured ones. A printed test bar of each material, bent and weighed, would replace them.
- Isotropic model. Real prints are weaker across layers (that is why the Z safety factor is given) and somewhat softer at partial infill.
- Falls are modelled as static loads (5W). The real peak force depends on what the robot lands on.
- The support legs are not modelled. With them, the hub is held on both sides and the deflections are smaller.
- Voxel stress peaks sit at the fixture and at sharp corners. The 99.5th percentile is used, as in `voxel_fea.m`.
