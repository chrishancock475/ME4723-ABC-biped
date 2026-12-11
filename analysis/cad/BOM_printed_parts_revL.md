# Printed parts BOM: walker rev L (2026-12-04)

One robot. Assembly: `analysis/cad/new_parts/walker assy revL.SLDASM`. Print files: `STL for printing/`. Details for each part are in `analysis/cad/PART_REGISTER.md` (section "Rev L").

**Materials:**
- **ABS-CF:** Inland 1.75 mm ABS-CF (Micro Center SKU 772244). Use it for the three main leg links: thigh 104, left shin 105, right shin 111.
- **ABS:** every other printed part.

**Printer:** Bambu Lab H2S. ABS-CF needs the hardened steel nozzle (standard on the H2S), 250–290 °C and a 60 °C plate. Print ABS with the chamber heated. **Slicer settings for the ABS-CF parts: `PRINT_SETTINGS_ABS-CF_H2S.md`.**

| # | Part no. | Rev | Part | Qty | Material | Print file (`STL for printing/`) | Volume each [cm³] | Solid mass each [g] | Print orientation / notes |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 101 | K | Arduino chassis, nut pockets | 1 | ABS | `101-K arduino chassis nut pockets (print 1).STL` | 78.1 | 81.2 | Upright, floor on the plate |
| 2 | 102 | G | Battery drop bracket, nut bosses | 1 | ABS | `102-G battery drop bracket nut bosses (print 1).STL` | 9.6 | 10.0 | |
| 3 | 103 | C | 18650 holder, screw mount: **not printed** (user, 2026-12-10: the robot uses the Arduino kit's holder, drilled for two M3 countersunk screws; FAB-103) | 0 | (kit part) | `103-C kit 18650 holder screw mount v3 (print 1).STL` | 20.1 | 20.9 | Unchanged since rev J |
| 4 | 104 | K | Thigh linkage, nut wells | **2** | **ABS-CF** | `104-K thigh linkage nut wells CF (print 2).STL` | 33.8 | 37.1 | Flat inboard (horn-pocket) face on the plate; the rim, wells and pockets face up |
| 5 | 105 | M | Shin and foot, **left** | 1 | **ABS-CF** | `105-M shin left nut wells CF (print 1).STL` | 71.4 | 78.5 | On its side, as 105-J was printed |
| 6 | 111 | C | Shin and foot, **right** | 1 | **ABS-CF** | `111-C shin right nut wells CF (print 1).STL` | 71.4 | 78.5 | On its side; not interchangeable with 105-M (the foot tab is handed) |
| 7 | 106 | D | Hip support body, left | 1 | ABS | `106-D hip support body left nut pockets (print 1).STL` | 6.1 | 6.3 | Standing on its front face (the label is on that face) |
| 8 | 107 | D | Hip support body, right | 1 | ABS | `107-D hip support body right nut pockets (print 1).STL` | 6.1 | 6.3 | Standing on its front face (the label is on that face) |
| 9 | 108 | D | Support leg (hip outer + knee inner) | **4** | ABS | `108-D support leg screws moved 2 mm (print 1).STL` | 6.9 | 7.2 | Lying on its outside face (ring upright). The robot uses 108-D; 108-C (`108-C support leg round ring (print 4).STL`) is the same leg with the holes where the CAD model has them |
| 10 | 109 | D | Knee support body, left | 1 | ABS | `109-D knee support body left nut pockets (print 1).STL` | 7.2 | 7.4 | Standing on the end face that points up the thigh |
| 11 | 110 | D | Knee support body, right | 1 | ABS | `110-D knee support body right nut pockets (print 1).STL` | 7.2 | 7.4 | Standing on the end face that points up the thigh |

**14 printed parts per robot:** 10 numbers, with 104 × 2 and 108 × 4 (103 is the kit's holder, not printed).

## Totals per robot (solid parts, 100 % infill)

| Material | Parts | Volume | Solid mass |
|---|---|---|---|
| ABS | 101, 102, 106, 107, 108 × 4, 109, 110 (9 parts) | 141.8 cm³ | 147 g at 1.04 g/cm³ |
| ABS-CF | 104 × 2, 105, 111 (4 parts) | 210.3 cm³ | 231 g at 1.10 g/cm³ (assumed: the seller lists no density) |
| **All** | **14 parts** | **352.1 cm³** | **378 g** |

At the infill the team prints, the parts weigh less; the sim assumes 85 % for thighs and supports and 70 % for shins.

**Filament to buy:** allow about 25 % on top for brims, purge and failed prints:
- about **0.18 kg ABS**;
- about **0.29 kg ABS-CF**.

One 1 kg spool of each covers more than three robots' worth of parts.

## Notes

- **Not printed:** the screws, nuts and servo horns (hardware 201–211), the servos, the boards and the 18650 cell. Hardware per robot is in `PART_REGISTER.md`; rev L uses **24 M2 nuts (204)**, 8 more than rev K, because every nut now sits in a pocket. The support-leg screws at the hips are **M2 × 10 (206), 4 per robot**: their nuts sit in pockets under the arch.
- **Handed parts:** 105-M (left shin) and 111-C (right shin) are mirror images. So are 106-D / 107-D and 109-D / 110-D. Check the engraved number before assembly.
- **Where the nuts go:** each print has hex pockets or wells for its nuts; see "Where each nut goes now" in `PART_REGISTER.md`. Clear any stringing out of the pockets before fitting the nuts.
- **Not printed yet:** none of the rev L parts has been printed. The robot today has the rev K / J parts in ABS (101-J, 102-F, 104-J, 105-L, 111-B, 106-C, 107-C, 108-D, 109-C, 110-C).
