# Part register

Every part and STL gets a part number and a rev. The label `<number> <rev>` is engraved on the part, 0.6 mm deep in Arial bold, so it can be read on the printed part. File names start with `<number>-<rev>`. A new rev bumps the letter, re-engraves the label and adds a row here. Numbers are never reused. Rev letters I and O are skipped.

The labels are added by `label_revG.ps1` (revs up to H / B) and `build_revJ_hardware.ps1` (101-J, 104-C, 105-C), using `SwBuild.EngraveText`. Face-sketch text can only run along the face sketch's x axis; EngraveText reports that axis if the direction is wrong.

## Current (print these)

| Part no. | Rev | Part | SolidWorks file (`new_parts/`) | STL (`STL for printing/`) | Label |
|---|---|---|---|---|---|
| 101 | J | Arduino chassis: USB hole on the +X wall, holes for M2 / M2.5 screws + nuts | `101-J arduino chassis revJ hardware.SLDPRT` | `101-J arduino chassis revJ hardware (print 1).STL` | "101 J", 6 mm tall, on the outer face of the +Z wall, below the window (Y −8..−2) |
| 102 | F | Battery drop bracket, 70 mm (v6) | `102-F battery drop bracket v6 70mm.SLDPRT` | `102-F battery drop bracket v6 70mm (print 1).STL` | "102 F", 4 mm tall, under the long plate, beside the +X screw (X 14..28, Z 4.5..8.5) |
| 103 | C | 18650 holder, screw mount (v3) | `103-C kit 18650 holder screw mount v3.SLDPRT` | `103-C kit 18650 holder screw mount v3 (print 1).STL` | "103 C", 3.5 mm tall, on the +X end wall; only 0.4 mm deep because the wall is 1.5 mm |
| 104 | C | Thigh linkage (print 2): M2 horn and knee-servo tab holes | `104-C thigh linkage M2 horn.SLDPRT` | `104-C thigh linkage M2 horn (print 2).STL` | "104 C", 4.5 mm tall, on the flat face (Y 5) between the servo-window screw hole and the neck cut-outs |
| 105 | C | Shin and foot (print 2): M2 horn holes | `105-C shin and foot M2 horn.SLDPRT` | `105-C shin and foot M2 horn (print 2).STL` | "105 C", 5 mm tall, centred on the foot's flat side face (Y 15, Z 5..10), not on the sole |

## Trial parts: outer hip support (2026-11-27, not in the assembly yet)

Why: standing on one foot the robot leans 7.5° toward the lifted leg (`analysis/results_physics/asbuilt_100mm_legs.md` section 9). Each thigh hangs from its hip servo on one side only. These parts hold the thigh on both sides of the hip. They are untested: nobody has measured yet which part gives (servo shaft, horn, thigh plate), so the gain is not known. Built by `build_hip_support.ps1`, fit-checked by `check_hip_support.py` (thigh swung −30° to +60°: no interference; picture `mockups/hip_support_preview.png`).

| Part no. | Rev | Part | SolidWorks file (`new_parts/`) | STL (`STL for printing/`) | Label |
|---|---|---|---|---|---|
| 104 | D | Thigh = 104-C + pivot boss on the outer face at the hip axis (flange Ø18 × 2, journal Ø12 × 14, Ø6 hole carried through), top 11 mm of the two outer ribs cut away | `104-D thigh linkage hip boss.SLDPRT` | `104-D thigh linkage hip boss (print 2).STL` | "104 D", where "104 C" was |
| 106 | A | Hip support body, left: 5 mm foot plate on the two hip-servo tab screws, upright, arch over the thigh | `106-A hip support body left.SLDPRT` | `106-A hip support body left (print 1).STL` | "106 A", 4 mm tall, on the upright's outer face |
| 107 | A | Hip support body, right (mirror image of 106) | `107-A hip support body right.SLDPRT` | `107-A hip support body right (print 1).STL` | "107 A", same place |
| 108 | A | Hip support outer leg, same part on both sides: tongue on the arch, journal ring (bore Ø12.3, 11.7 mm long) on the hip axis | `108-A hip support outer leg.SLDPRT` | `108-A hip support outer leg (print 2).STL` | "108 A", 4 mm tall, on the outside face |

- **Extra hardware:** 4 × M2 × 12 pan head (they replace the 4 hip-servo tab screws 206: foot 2.9 + tab 2 + wall 5 + nut) and 4 × M2 × 8 pan head (205) for the outer legs. The M2 × 8 screws cut their own thread in Ø1.8 pilot holes in the arch; there are no nuts there.
- **Print:** 106, 107 and 108 standing on their front face (the long flat side face that the journal ring's 45° point ends on). No supports needed. 104-D as 104-C, flat inner face down. 106 / 107 are 5.4 cm³ each, 108 is 6.9 cm³, 104-D is 1.2 cm³ more than 104-C.
- **Assemble, per hip:**
  1. Thigh off. Body 106 / 107 over the servo's case onto its tabs, two M2 × 12 into the nuts inside the wall.
  2. Thigh 104-D with its horn onto the servo spline; the horn's centre screw goes in through the boss.
  3. Outer leg 108 from outside: ring over the boss, tongue on the arch, two M2 × 8 from the top.
- **Fits:** journal Ø12.0 in Ø12.3; ring face 0.3 mm from the thigh's flange; arch 2.5 mm above the thigh's round top; horn screw heads 0.7 mm from the ring. A printed Ø12.3 hole usually comes out tight: ream or sand it until the thigh swings freely. The servo has to turn the leg against this bearing.
- **Not done:** the parts are not in `walker assy revJ.SLDASM`; 104-C stays the current thigh until the support is tried. The left body's lower edge is level with the top of the USB hole in the +X wall (the hole is 8.0 to 17.5 mm below the hip axis); check that the plug still goes in.

## Hardware (bought, not printed or engraved; rev A)

Quantities for one robot. All are in `walker assy revJ.SLDASM`.

| Part no. | Part | Qty | Where |
|---|---|---|---|
| 201 | M3 hex nut | 4 | battery mount: 2 on the bracket-to-floor screws (flush nut pockets in the floor), 2 on the holder screws |
| 202 | M3 × 8 socket head screw | 2 | bracket to chassis floor, from below |
| 203 | M3 × 10 flat (countersunk) head screw | 2 | 18650 holder to the bracket |
| 204 | M2 hex nut | 16 | 8 on the horn screws, 4 on the knee-servo tab screws, 4 inside the chassis walls on the hip-servo tab screws |
| 205 | M2 × 8 pan head screw | 8 | through each servo horn arm: 2 per joint, at the outer horn holes (13.5 mm from the axis) |
| 206 | M2 × 10 pan head screw | 8 | servo tabs: 4 knee servos to the thighs, 4 hip servos to the chassis walls |
| 207 | M2.5 × 16 pan head screw | 4 | Motor Carrier corners, from the top through the board and the standoffs |
| 208 | M2.5 hex nut | 4 | under the chassis floor on the carrier screws |
| 209 | M2 × 4 servo horn screw | 4 | each horn onto its servo spline (comes with the servo) |
| 210 | Servo horn, double arm | 4 | in each link's horn pocket; drill its arm holes 13.5 mm from the centre to 2.2 mm for the M2 screws |

Only the outer horn holes (±13.5 mm) get screws: at the inner holes (±6 mm) the servo body is 1 mm from the link, so a nut does not fit.

## Assemblies

- **`walker assy revJ.SLDASM`** (current): every part above, with every screw and nut. Built by `build_revJ_hardware.ps1`. 0 mate errors (`fix_revJ_mate.ps1` re-made the knee-servo concentric mate that used the old thigh's loose peg).
  - **Interferences left:** the 4 horn screws in the servo splines, which are expected because the spline is modelled solid. Also the known items: the feet's inward tabs overlap with the legs straight down, plus the XT30 envelope and the Nano header seats.
- **`walker assy revJ rest pose.SLDASM`:** the same, legs in the rest pose (hips ±7.5°). This file has its mates suppressed and free copies for the mirrored right-leg parts (`pose_revJ_rest.ps1`). There is no foot-tab overlap.
- **Pictures:** `renders_revJ/` (`render_revJ.m` from per-part STLs, `export_revJ_stls.ps1`).
- **Rev G:** `walker assy revG.SLDASM` is the same robot without the M2 / M2.5 hardware.

Each thigh and shin label faces outward on one leg and inward on the other, because both legs use the same part. In the team assembly the right thigh, shin and knee servo are mirrored components of the left ones.

## Rev history

- **101 chassis:** B board inside → C battery screw → C light → G USB → H USB → J hardware (rev D–F assemblies used C light).
  - **G** (superseded 2026-11-20) had the USB hole on the −X wall: the CAD Nano's port faces −X, but on the real robot it faces +X.
  - **H** (`build_revH.ps1`) moves the same 12.5 × 9.5 mm hole to the +X wall (Y 10.6..20.1, Z ±6.25).
  - **J** (2026-11-23, `build_revJ_hardware.ps1`):
    - the 4 hip-servo tab holes in the side walls go from 1.6 to 2.4 mm (M2 + nut inside the wall);
    - the 4 carrier standoff holes go from 2.5 to 2.9 mm (M2.5 + nut under the floor).
- **102 bracket:** v1 = A, v2 = B, v3 = C, v4 = D, v5 70 mm = E, v6 70 mm = F. Only F is labelled.
- **104 thigh:** A = team original, B = opt.
  - **C** (2026-11-23) opens the 2 outer horn holes from 1.5 to 2.2 mm and the 2 knee-servo tab holes from 2.0 to 2.4 mm. It also deletes the loose Ø6 × 5 mm peg body left in the knee window by the team original, which would have printed as a loose plug and clashed with the knee servo.
- **105 shin and foot:** A = team original, B = opt. **C** (2026-11-23) opens the 2 outer horn holes from 1.5 to 2.2 mm.
- **Superseded files:** all older print files (unlabelled ones, 101-G, 101-H, 104-B, 105-B) are in `STL for printing/superseded`. The unnumbered SLDPRTs in `new_parts/` are build-script outputs: don't print them.
