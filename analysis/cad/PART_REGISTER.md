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

## Trial parts: outer hip support (2026-11-27; in their own assembly since 2026-11-28)

Why: standing on one foot the robot leans 7.5° toward the lifted leg (`analysis/results_physics/asbuilt_100mm_legs.md` section 9). Each thigh hangs from its hip servo on one side only. These parts hold the thigh on both sides of the hip. They are untested: nobody has measured yet which part gives (servo shaft, horn, thigh plate), so the gain is not known. Built by `build_hip_support.ps1`, fit-checked by `check_hip_support.py` (thigh swung −30° to +60°: no interference; picture `mockups/hip_support_preview.png`).

| Part no. | Rev | Part | SolidWorks file (`new_parts/`) | STL (`STL for printing/`) | Label |
|---|---|---|---|---|---|
| 104 | D | Thigh = 104-C + pivot boss on the outer face at the hip axis (flange Ø18 × 2, journal Ø12 × 14, Ø6 hole carried through), top 11 mm of the two outer ribs cut away | `104-D thigh linkage hip boss.SLDPRT` | `104-D thigh linkage hip boss (print 2).STL` | "104 D", where "104 C" was |
| 106 | A | Hip support body, left: 5 mm foot plate on the two hip-servo tab screws, upright, arch over the thigh | `106-A hip support body left.SLDPRT` | `106-A hip support body left (print 1).STL` | "106 A", 4 mm tall, on the upright's outer face |
| 107 | A | Hip support body, right (mirror image of 106) | `107-A hip support body right.SLDPRT` | `107-A hip support body right (print 1).STL` | "107 A", same place |
| 108 | A | Hip support outer leg, same part on both sides: tongue on the arch, journal ring (bore Ø12.3, 11.7 mm long) on the hip axis. **Superseded by B:** made for the thigh where the CAD model has it; on the robot the ring would stand 1.7 mm inside the thigh's flange | `108-A hip support outer leg.SLDPRT` | `superseded/108-A hip support outer leg (print 2).STL` | "108 A", 4 mm tall, on the outside face |
| 108 | B | Hip support outer leg for the thigh as it sits on the robot, 2 mm further out from the midline than in the model (measured on the fitted parts, 2026-11-28). = 108-A with the ring, the leg plate and the outside face 2 mm further out (outside face 76 mm from the midline, ring 64.3 to 76) and the tongue 2 mm longer; the two screw holes stay over the arch's pilot holes. 7.1 cm³ | `108-B hip support outer leg.SLDPRT` | `108-B hip support outer leg (print 2).STL` | "108 B", same place |

- **Extra hardware:** 4 × M2 × 12 pan head (part 211; they replace the 4 hip-servo tab screws 206: foot 2.9 + tab 2 + wall 5 + nut) and 4 × M2 × 8 pan head (205) for the outer legs. The M2 × 8 screws cut their own thread in Ø1.8 pilot holes in the arch; there are no nuts there.
- **Print:** 106, 107 and 108 standing on their front face (the long flat side face that the journal ring's 45° point ends on). No supports needed. 104-D as 104-C, flat inner face down. 106 / 107 are 5.4 cm³ each, 108 is 6.9 cm³, 104-D is 1.2 cm³ more than 104-C.
- **Assemble, per hip:**
  1. Thigh off. Body 106 / 107 over the servo's case onto its tabs, two M2 × 12 into the nuts inside the wall.
  2. Thigh 104-D with its horn onto the servo spline; the horn's centre screw goes in through the boss.
  3. Outer leg 108 from outside: ring over the boss, tongue on the arch, two M2 × 8 from the top.
- **Fits:** journal Ø12.0 in Ø12.3; ring face 0.3 mm from the thigh's flange; arch 2.5 mm above the thigh's round top; horn screw heads 0.7 mm from the ring. A printed Ø12.3 hole usually comes out tight: ream or sand it until the thigh swings freely. The servo has to turn the leg against this bearing.
- **108-B (2026-11-28):** built by `build_108B.ps1` (log `build_108B_log.txt`); only 108 changed, 104-D / 106-A / 107-A are as printed. Fit check `python check_hip_support.py --leg-rev B --thigh-out 2`: no interference with the thigh swung −30° to +60°, ring face 0.3 mm from the flange, both screw holes over the pilot holes; picture `mockups/hip_support_preview_108-B.png`. Why the thigh sits 2 mm out (horn seat, spline depth or the servo's position) has not been looked into, and only one hip was measured.
- **Assembly:** `walker assy revJ hip support.SLDASM` (see Assemblies). Since the rebuild of 2026-11-28 it holds 108-B and both legs 2 mm further out, as on the robot (`build_revJ_hip_support.ps1 -ThighOut 2`). The parts are not in `walker assy revJ.SLDASM`; 104-C stays the current thigh until the support is tried.
- **Not done:** The left body's lower edge is level with the top of the USB hole in the +X wall (the hole is 8.0 to 17.5 mm below the hip axis); check that the plug still goes in.

## Trial parts: knee support (2026-11-28; in the trial assembly, not printed yet)

Why: with the hip supports fitted the robot still leans 6.9° standing on one foot (7.5° before; `analysis/results_physics/asbuilt_100mm_legs.md` section 17), and a front photo shows a kink at the knee. The shin hangs from the knee servo on one side only, as the thigh did from the hip servo. The knee servo sits on the thigh's inboard face the same way the hip servo sits on the chassis wall, turned a quarter turn, so the knee support is the hip support turned that way. Built by `build_knee_support.ps1`, fit-checked by `check_knee_support.py` (shin swung from 110° folded back to 15° forward, the knee's whole travel: no interference; picture `mockups/knee_support_preview.png`). Made for the shin sitting 2 mm further from the thigh than in the model, the same offset as measured at the hip; **that offset has not been measured at the knee.**

| Part no. | Rev | Part | SolidWorks file (`new_parts/`) | STL (`STL for printing/`) | Label |
|---|---|---|---|---|---|
| 105 | D | **Superseded by E the same day** (its straight edge below the round top comes within 1.1 to 1.5 mm of the knee body's arch when the knee bends forward). Shin = 105-C + pivot boss on the inboard face at the knee axis (flange Ø18 × 2, journal Ø12 × 14, Ø6 hole carried through): the boss of 104-D | `105-D shin and foot knee boss.SLDPRT` | `superseded/105-D shin and foot knee boss (print 2).STL` | "105 D", where "105 C" was |
| 105 | E | Shin = 105-D with 2 mm taken off both shoulders over the 14 mm below the knee axis (18.1 mm from the centre line instead of 20, with 45° run-outs), so the knee can bend forward under the arch. Both sides, because the same shin is used on both legs | `105-E shin and foot knee boss relieved.SLDPRT` | `105-E shin and foot knee boss relieved (print 2).STL` | "105 E", where "105 C" was |
| 109 | A | **Superseded by B the same day.** Knee support body, left knee: foot plate on the knee servo's two tab screws on the thigh's inboard face, upright, arch passing 2.5 mm in front of the shin's round top. Like hip body 107 (the mirror type), with the upright and arch moved up the thigh (4 mm below the knee axis to 24.5 mm above) so the shin clears them at 15° forward | `109-A knee support body left.SLDPRT` | `superseded/109-A knee support body left (print 1).STL` | "109 A", 4 mm tall, on the upright's inboard face |
| 110 | A | **Superseded by B.** Knee support body, right knee (mirror image of 109) | `110-A knee support body right.SLDPRT` | `superseded/110-A knee support body right (print 1).STL` | "110 A", same place |
| 109 / 110 | B | Rev A with a 2 mm chamfer on the arch's lower rear corner (toward the shin). It opens the gap to the shin at the knee's forward bend only a little: 1.6 mm at +12° (A: 1.3) and 1.2 mm at +15° (A: 0.8). What limits the gap is the shin's straight front edge just below its round top, which swings out to 20.6 mm from the knee axis while the arch's back face is at 22.5: see "Open" below | `109-B knee support body left.SLDPRT`, `110-B knee support body right.SLDPRT` | `109-B knee support body left (print 1).STL`, `110-B knee support body right (print 1).STL` | "109 B" / "110 B" |
| 108 | B | The knee's inner leg is the hip's outer leg, unchanged: 2 more per robot (4 in all). Tongue on the front of the arch, ring on the shin's boss | see above | see above | "108 B" |

- **Extra hardware for both knees:** 4 × M2 × 12 pan head (211) in place of the 4 knee-servo tab screws 206, from the thigh's outer face as now, nut (204) on the foot plate; 4 × M2 × 8 (205) through the tongues into the arch's Ø1.8 pilot holes.
- **Print:** 109 / 110 standing on the end face that points up the thigh (the long flat face the foot plate, upright and arch all start on). 105-E as 105-C. 109 / 110 are 6.0 cm³ each, 105-E is 1.25 cm³ more than 105-C.
- **Assemble, per knee:** shin off; body over the knee servo's case onto its tabs, two M2 × 12; shin 105-E with its horn onto the spline (the centre screw goes in through the boss); 108-B from the inboard side, ring over the boss, tongue on the front of the arch, two M2 × 8 from the front.
- **Fits:** as at the hip (journal Ø12.0 in Ø12.3, ring face 0.3 mm from the flange, arch 2.5 mm from the shin's round top). The body covers part of the thigh's "104" label.
- **Walking motion (2026-11-28, with 105-E and 109-B / 110-B):** `analysis/check_support_walk.py b18_rigid b18_give12` moves every component of the trial assembly through two simulated walks of the 47 mm gait (hip -10 to +42 deg, knee -82 to +12 deg; rigid hips and 12 deg/N m). No contact found. Smallest gaps: left leg to right leg 2.3 mm (the two foot tabs, as before; no support comes closer to the other leg than that); shin to its own thigh body 4.1 to 4.5 mm (shin to the inner leg 108-B; with 105-D and the rev A bodies it was 1.4 to 1.6 mm, shin to the arch); thigh body to torso 5.2 mm (thigh to a hip tab screw head); shin to torso 20 mm (battery holder). The joints themselves are left out there and covered by the two fit checks.
- **The shin-to-arch gap at the forward knee bend (2026-11-28):** with 105-D it was thin (1.1 to 1.5 mm at +15° to +12°; the body chamfer of rev B changed that little). The user chose to relieve the shin: with 105-E and 109-B / 110-B the round top's 2.5 mm design gap is the smallest gap at every knee angle, and the shin's edge below it stays 3.8 mm or more away up to +15° (`check_knee_support.py`; no interference even at +20°). Section drawing of the options: `mockups/knee_gap_options.png`.
- **Not checked:** the foot plate's 0.03 mm hole offset against the thigh's holes; whether the knee really has the 2 mm offset.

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
| 211 | M2 × 12 pan head screw | 0 (4 with the hip support, 4 more with the knee support) | only with the trial hip support: the 4 hip-servo tab screws, through the support body's foot plate, in place of 4 of the 206 |

Only the outer horn holes (±13.5 mm) get screws: at the inner holes (±6 mm) the servo body is 1 mm from the link, so a nut does not fit.

## Assemblies

- **`walker assy revJ.SLDASM`** (current): every part above, with every screw and nut. Built by `build_revJ_hardware.ps1`. 0 mate errors (`fix_revJ_mate.ps1` re-made the knee-servo concentric mate that used the old thigh's loose peg).
  - **Interferences left:** the 4 horn screws in the servo splines, which are expected because the spline is modelled solid. Also the known items: the feet's inward tabs overlap with the legs straight down, plus the XT30 envelope and the Nano header seats.
- **`walker assy revJ hip support.SLDASM`** (trial, 2026-11-28): a copy of rev J with the outer hip support on both hips and, since the last rebuild that day, the knee support on both knees (the file name is from the first version). Built by `build_revJ_hip_support.ps1`, which leaves rev J unchanged.
  - **Changed against rev J:** thighs 104-D in place of 104-C; both legs 2 mm further out along the hip axis, as measured on the robot (the thigh's face mate to the hip servo is a 2 mm distance mate; knee servos, shins and the hardware on the legs follow); bodies 106-A (left, +X) and 107-A (right); an outer leg 108-B on each side; the 4 hip-servo tab screws are M2 × 12 (211) with their heads on the foot plates; 4 more M2 × 8 (205) from the top through the tongues. Hardware in this file: 204 × 16, 205 × 12, 206 × 4, 211 × 4, the rest as rev J.
  - **Checks in the build log:** every added part's box matches the design position to 0.2 mm; 0 mate errors (the right thigh's hip mate used the edge of the 6 mm hole, which the boss covers, and is re-made on the boss); 13 interferences = the 9 of rev J plus the 4 M2 × 8 screws in their Ø1.8 pilot holes (0.003 cm³ each, the thread they cut). Legs straight down only: the swing of the thigh inside the support is checked by `check_hip_support.py`, not here.
  - **Knee supports in it:** shins 105-E in place of 105-C, moved 2 mm toward the midline away from their knee servos (the shin's face mate to the knee servo is a 2 mm distance mate; with the thighs 2 mm out the shins are back where rev J has them, 41 mm from the midline); body 109-B on the left thigh and 110-B on the right; a 108-B on each knee as the inner leg; the 4 knee-servo tab screws are M2 × 12 (211) with their nuts on the foot plates; 4 more M2 × 8 from the front through the tongues. Hardware in this file now: 204 × 16, 205 × 16, 206 × 0, 211 × 8. 86 components, 0 mate errors, 17 interferences = the 9 of rev J plus the 8 M2 × 8 screws in their pilot holes. `-NoKnee` builds it without the knee parts.
  - **Constraints (2026-11-28):** the chassis is fixed and every part that was only placed by its position (all the screws, nuts and horns of rev J, and everything added here) has a lock mate to the body it rides on: 37 to the chassis, 14 to each thigh, 6 to each shin, 77 in all. No part is left loose. What stays free are the robot's joints: the right leg's hip and knee angles (the left thigh, shin and both left servos follow through the team's `MirrorComponent1`). SolidWorks therefore shows the 46 parts of the legs as under-defined and the 40 of the torso as fully defined. Rev J itself is not changed: its hardware is still only placed by position.
  - **Pictures:** `new_parts/assembly_revJ_hip_support_robot.png`, `_knees.png`, `_hips_front.png` (both legs from the front), `_left_hip.png` (from before the knee parts). (The four `_isometric/_bottom/_front/_right.png` views from the build are zoomed far out.)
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
