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

## Rev K: stiffer links held on both sides of each joint (2026-11-29, designed, NOT printed)

Why: standing on one foot the chassis leans 7° with the hip and knee supports fitted (7.3° and 7.1°, 2026-11-29), as it did with none (7.5°). `link_bending.py` puts the bending of the links themselves at about 1.0° (thigh 104-D) + 0.5° (shin 105-E) at 0.2 N m: the 5 mm plate at each end of a link is the soft part. A journal Ø12.0 in a bore Ø12.3 that is 11.7 mm long can also tilt 1.5° before the ring carries anything. The servo's own play is not addressed by these parts.

Built by `build_revK_parts.ps1` (log `build_revK_parts_log.txt`); assembly `new_parts/walker assy revK.SLDASM` by `build_revK.ps1` (a copy of `walker assy revJ hip support.SLDASM`, which is kept unchanged, with these parts in the same places; 0 mate errors, the same 17 interferences as before). Fit check `check_revK_fit.py`; picture `mockups/revK_joints_preview.png`.

| Part no. | Rev | Part | SolidWorks file (`new_parts/`) | STL (`STL for printing/`) | Label |
|---|---|---|---|---|---|
| 104 | E | Thigh = 104-C + on the outer face: hip hub rim (r 19.5, 8 mm tall) with a well r 10.5 for the support's ring and two 6.6 mm access holes over the horn-arm screws, pivot journal Ø12 × 14 with the Ø6 bore, the channel between the neck ribs filled, a rail each side of the servo window and a cross bar at the knee end. On the inboard face: **bearing collar** r 17 to 19.6, 3.8 mm tall, about the hip axis, slotted at the horn pocket's tips. Sideways bend 0.16° at 0.2 N m (104-D: 1.00°). 40.0 cm³ (104-D: 19.3). **Supersedes D** | `104-E thigh linkage stiff hubs.SLDPRT` | `104-E thigh linkage stiff hubs (print 1).STL` | "104 E", where "104 D" was |
| 104 | F | Thigh = 104-E **without the bearing collar** and lighter (2026-11-29, user: print it with the part number on the bed, and cut material). The inboard face is flat again, so it prints on that face with no supports. Hub rim = an outer wall (r 16.5 to 19.5) and a wall round the ring well (r 10.5 to 13) joined by a spine 15 mm wide, with a pocket each side; one centre rib 5 mm wide in the neck instead of the full fill; knee-end rails 5 mm wide instead of 10. Sideways bend 0.23° (104-E 0.16°, 104-D 1.00°). 31.8 cm³ (104-E 40.6, 104-D 20.9). **Without the collar the hip has no inner bearing:** the pad of 106-B / 107-B has nothing to run on and the thigh is held by the servo and the outer ring only, as with 104-D. Fits the rev K assembly in place of 104-E (nothing new sticks out); not swapped into the assembly file | `104-F thigh linkage flat face light.SLDPRT` | `104-F thigh linkage flat face light (print 2).STL` | "104 F", where "104 E" was |
| 105 | F | Shin = 105-C + the same at its knee hub: rim r 18 with the well and access holes, journal and bore on the inboard face, neck filled, shoulders relieved as 105-E, bearing collar on the outboard face. Sideways bend 0.13° (105-E: 0.50°). 73.6 cm³ (105-E: 61.3). **Supersedes E** | `105-F shin and foot stiff hub.SLDPRT` | `105-F shin and foot stiff hub (print 1).STL` | "105 F", where "105 E" was |
| 104 | G | Thigh = 104-F + a **7.6 mm hole at the hub** for the horn's hub, from the pocket face through the plate and the well's floor (the pocket there was 7.2 mm and the hole 6 mm; the user has had to drill printed parts to 7.6). The journal keeps its 6 mm bore. Flat inboard face, prints on it with no supports. Bend 0.23°, 31.7 cm³. **Supersedes E and F: print this one.** Use hip bodies 106-C / 107-C with it | `104-G thigh linkage flat face horn hole.SLDPRT` | `104-G thigh linkage flat face horn hole (print 2).STL` | "104 G", where "104 F" was |
| 105 | G | Shin = 105-F + the same 7.6 mm hub hole + **collar slots 4.8 mm wide** instead of 2.4. The horn pocket is 3.7 to 4.0 mm wide where the collar crosses it, so on 105-F (and on 104-E) the horn could not be put in: **do not print 105-F or 104-E**. Bend 0.13°, 73.4 cm³. Needs supports (collar face down). **Supersedes F** | `105-G shin and foot horn hole wide slots.SLDPRT` | `105-G shin and foot horn hole wide slots (print 1).STL` | "105 G", where "105 F" was |
| 104 | H | Thigh = 104-G + **the neck's two outer bars carried on below the cross bar**, down both sides of the servo window to the end of the part (7 to 9.5 mm from the centre line, 8 mm tall). On the printed 104-G the three neck bars stopped at the cross bar and the knee end was held by that bar and the two outer rails only (user, with a photo of the print, 2026-11-29). Flat inboard face, prints on it with no supports. Bend 0.21°, 33.3 cm³. **Supersedes G** | `104-H thigh linkage bars to the knee end.SLDPRT` | `104-H thigh linkage bars to the knee end (print 3).STL` | "104 H", where "104 G" was |
| 105 | H | Shin = 105-G lightened as the thigh was: hub rim as an outer wall and a wall round the ring well joined by a spine 15 mm wide, a pocket each side, and one centre rib 5 mm wide in the neck instead of the full fill. Bend 0.17° (105-G 0.13°, 105-E 0.50°), 69.9 cm³ (105-G 73.4). Collar, wide slots and 7.6 mm hub hole as 105-G; needs supports (collar face down). **Supersedes G** | `105-H shin and foot light hub.SLDPRT` | `105-H shin and foot light hub (print 1).STL` | "105 H", where "105 G" was |
| 104 | J | Thigh = 104-H + **the neck's two outer bars joined to the cross bar**: they ended 1.5 mm above it (z 32 against 30.5), with only the plate and the centre rib between, and the bars carried down in rev H did not line up with them (user, pointing at that spot on the printed 104-G; no rev I). A block 19 mm wide at the cross bar narrowing to 14.4 mm joins them. Checked on the print file: raised material at least 8.2 mm wide along the whole part, no break. Bend 0.21°, 33.5 cm³. Flat inboard face, no supports. **Supersedes H: print this one** | `104-J thigh linkage unbroken bars.SLDPRT` | `104-J thigh linkage unbroken bars (print 3).STL` | "104 J", where "104 H" was |
| 105 | J | Shin = 105-H + **one bar from inside the foot to the hub**: the centre rib is 7 mm wide (was 5) and runs on down into the foot (from 26 mm above the sole to 6 mm; on rev H it stopped where the foot's gusset comes to a point), and the two outer neck bars, which stopped about 5 mm short of the hub rim, are joined to it. Checked on the print file: raised material at least 10.2 mm wide along the whole part, no break. Bend 0.15°, 71.2 cm³. Collar, wide slots and 7.6 mm hub hole as before; needs supports. **Supersedes H: print this one** | `105-J shin and foot continuous bar.SLDPRT` | `105-J shin and foot continuous bar (print 1).STL` | "105 J", where "105 H" was |
| 106 | B | Hip support body, left = rev A + a **bearing pad** under the arch (x 51.5 to 56.4 from the midline, concave r 19.8 about the hip axis) that sits over the thigh's collar. **Supersedes A** | `106-B hip support body left.SLDPRT` | `106-B hip support body left (print 1).STL` | "106 B", on the upright's outer face, 3 mm lower than "106 A" |
| 107 | B | Hip support body, right (mirror image of 106-B). **Supersedes A** | `107-B hip support body right.SLDPRT` | `107-B hip support body right (print 1).STL` | "107 B" |
| 106 | C | Hip support body, left = rev B + a **second bearing pad** under the arch, 56.4 to 62 mm from the midline, concave r 20.2 about the hip axis, over the round top of the thigh plate itself (r 20, 0.2 mm play). Made for thigh 104-F, which has no collar; it also fits 104-E (collar under the first pad, plate under the second). The second pad stops 10 mm in front of the axis (the first at 14) so the plate's straight edge clears it at 60° forward. Fit check: no collision with 104-F or 104-E from −40° to +60°, gap 0.20 mm. 6.19 cm³. **Use C with 104-F; B only works with 104-E** | `106-C hip support body left.SLDPRT` | `106-C hip support body left (print 1).STL` | "106 C", where "106 B" is |
| 107 | C | Hip support body, right (mirror image of 106-C) | `107-C hip support body right.SLDPRT` | `107-C hip support body right (print 1).STL` | "107 C" |
| 108 | C | Support leg (hip outer leg and knee inner leg, 4 per robot) = 108-B with a **round** journal ring: the 45° point is gone, it would sweep through the links' hub rims. 6.9 cm³. **Supersedes B** | `108-C support leg round ring.SLDPRT` | `108-C support leg round ring (print 4).STL` | "108 C", on the outside face |
| 108 | D | Support leg = 108-C with the **two screw holes moved 2 mm along the leg** (made by the user in SolidWorks, 2026-11-30, not by script). **For the real robot only, not for the assembly:** the offset makes the leg pull on the link and take out the sag the legs have. The assembly (rev K) keeps 108-C. Measured on the print file: same volume as 108-C (6.88 cm³), only the hole surfaces differ, shifted 2.1 mm. Label changed from "108 C" to "108 D" by `relabel_108D.ps1` the same day (checked on the print file) | `108-D support leg round ring screws moved over 2mm.SLDPRT` | `108-D support leg screws moved 2 mm (print 1).STL` | "108 D", on the outside face |
| 109 | C | Knee support body, left = rev B + the foot plate carried 10 mm further down the thigh (to 24 mm below the knee axis, 16 mm wide) with a **bearing pad** on it below the knee axis (5 to 10.4 mm from the thigh's face, concave r 19.8) under the shin's collar. **Supersedes B** | `109-C knee support body left.SLDPRT` | `109-C knee support body left (print 1).STL` | "109 C" |
| 110 | C | Knee support body, right (mirror image of 109-C). **Supersedes B** | `110-C knee support body right.SLDPRT` | `110-C knee support body right (print 1).STL` | "110 C" |
| 105 | K | **Left** shin = 105-J with the **inward foot tab moved 8 mm toward the heel** along the R 200 sole (the tab's sketch turned 2.29° about the sole's centre; same tab: 42.1 mm long, 4 mm thick, to 61 mm from the foot's centre face, same fillets). Tab now −29.0 to +13.0 mm of arc from the part's centre line (105-J: ±21.0), toward part −x. Why (sim, 2026-11-30, batches v1 / v2 in `docs/claude_notes/abc-biped-cad-state.md`): while one foot is in the air the standing foot's contact sits in the heel half of its sole and every lift starts 2.8 mm from the rear end of the tab; the tab 8 mm toward the heel with 8 mm planned lean is the only setting that walks in all five error cases (rigid, 3° play, knees 2° and 3° back, knees 3° forward). Checked on the print file: everything but the tab and the label is vertex-for-vertex 105-J; the tab turned back lies on 105-J's tab; bottom on R 200.000; 71.07 cm³ (105-J 71.08). Needs supports, as 105-J. **Not printed, not in an assembly. 105-J stays the robot's shin until this is printed and tried.** Left leg only: see 111 | `105-K shin and foot left tab 8 mm to heel.SLDPRT` | `105-K shin and foot tab 8 mm to heel (print 1).STL` | "105 K", where "105 J" was |
| 111 | A | **Right** shin = 105-J with the tab moved 8 mm toward the heel, the mirror image of 105-K's tab (toward part +x: −13.0 to +29.0 mm). A new number because one shin part can no longer serve both legs: the same part sits on both sides turned half a turn about the vertical, so its +x is forward on the left leg and backward on the right. Same checks as 105-K; 71.08 cm³. Needs supports. Not printed, not in an assembly | `111-A shin and foot right tab 8 mm to heel.SLDPRT` | `111-A shin and foot right tab 8 mm to heel (print 1).STL` | "111 A", where "105 J" was |
| 105 | L | **Left** shin = 105-J with the inward foot tab moved **4 mm toward the heel** along the R 200 sole (the tab's sketch turned 1.15° about the sole's centre; part x −25.0 to +17.0). 2026-12-02, from the robot's recordings of 2026-12-01: the one-leg contact sits at −4 to −8 mm on the sole and the backward falls are the contact leaving the tab's rear end. Volume as 105-J. Not printed, not tried. | `105-L shin and foot left tab 4 mm to heel.SLDPRT` | `105-L shin and foot left tab 4 mm to heel (print 1).STL` | "105 L", where "105 J" was |
| 111 | B | **Right** shin = 105-J with the tab moved 4 mm toward the heel, the mirror image of 105-L's tab (part x −17.0 to +25.0). Not printed, not tried. | `111-B shin and foot right tab 4 mm to heel.SLDPRT` | `111-B shin and foot right tab 4 mm to heel (print 1).STL` | "111 B", where "105 J" was |
| 112 | A | **DO NOT PRINT (2026-12-02): the foot cannot be lifted, see the note below the table of 113-A in docs/claude_notes.** **Left** shin with the **frame foot** (nested flat feet, 2026-12-02). = 105-J with the inward tab cut off and flat plates 6 mm thick added on the sole plane: a rail under the leg 116 mm long (x ±58, y −10..15) and a toe bar and a heel bar 12 mm wide from the rail to 13 mm past the body midline (y −53.95); opening between the bars 92 mm. Floor-side ends chamfered 3 mm, bars' inner top edges 2.5 mm (lead-in). The sole is FLAT: this foot does not roll. Goes with 113-A and a flat-footed 20 mm step; **not for the rocker gait**. Box x[−58, 58] y[−54, 17] z[0, 120], 75.7 cm³ (105-J 71.2). Built by `build_nested_feet.ps1`. Not printed, not tried. | `112-A shin left frame foot.SLDPRT` | `superseded/112-A shin left frame foot (print 1).STL` | "112 A", where "105 J" was |
| 113 | A | **DO NOT PRINT (2026-12-02): goes with 112-A, which cannot be lifted; its 80 mm strip also digs 6 mm.** **Right** shin with the **pad foot**. = 105-J with the tab cut off and flat plates 6 mm thick: a strip under the leg 80 mm long (x ±40, y −10..15) and a tongue 42 mm long (x ±21) from the strip to 13 mm past the midline, which sits between 112-A's bars: 5 mm to a bar at a full 20 mm step, 18 mm from the tongue's tip to the other foot's rail. Floor-side ends chamfered (strip 3 mm, tongue 2.5 mm lead-in). Box x[−46.8, 46.8] y[−54, 17] z[0, 120], 75.9 cm³. Built by `build_nested_feet.ps1`. Not printed, not tried. | `113-A shin right pad foot.SLDPRT` | `superseded/113-A shin right pad foot (print 1).STL` | "113 A", where "105 J" was |

- **How it holds:** each link now runs in two bearings 15 mm apart: its collar under the body's pad next to the servo, and its journal in the leg's ring on the far side. Standing on a leg, the chassis presses down on the top of the thigh's collar while the ring lifts the journal; at the knee the pad pushes up on the shin's collar from below.
- **Fits (`check_revK_fit.py`, from the print files):** no collision with the thigh swung −40° to +60° and the shin −70° to +20°. Collar r 19.6 under pad r 19.8 (0.2 mm play); journal Ø12.0 in Ø12.3 as before; ring r 9.5 in the well r 10.5; pad ends 0.6 mm short of the link's face; collar ends 0.6 mm above the tab-screw heads (hip) and nuts (knee).
- **What it does not fix:** with both bearings at the loose end of their fit a joint can still tilt about 1.3° (old: 1.5°). The gain is in the bending (1.5° to 0.3° for the two links) and in taking the sideways load off the servo shaft. Tighter play needs a smaller pad radius after a trial print.
- **Print:** 108-C lying on its outside face (ring axis upright: the bore comes out round, no support). 106 / 107 and 109 / 110 as before (standing on the front face / on the end face that points up the thigh); the pads overhang by less than 45°. **104-E and 105-F need supports:** both faces now carry features. Put the inboard (pocket) face down: the collar stands on the bed and the plate needs 3.8 mm of support under it.
- **Weight:** as solid ABS each thigh is about 21 g heavier and each shin about 13 g, about +70 g on a 420 g robot (less at the usual infill). The simulation's masses and the balance gains have to be redone before these parts walk.
- **Quantities per robot (as in `walker assy revK.SLDASM` since 2026-11-29 16:30):** 104-J × 2, 105-J × 2 (in the assembly since 22:15), 106-C, 107-C, 108-C × 4, 109-C, 110-C. (First build of the assembly: 104-E, 105-F, 106-B, 107-B; 104-E and 105-F cannot take the horn.) Hip bodies printed from an STL saved before 16:25 that day have their two pilot holes 0.5 mm short: drill them 0.5 mm deeper with 1.8 mm, or reprint. Hardware unchanged (211, 205 as with the supports of 2026-11-28).
- **Assemble:** as before (body on the servo tabs, link onto the spline, leg on last). The link's collar slides under the pad along the axis.
- The STLs of 104-D, 105-E, 106-A, 107-A, 108-B, 109-B and 110-B are in `superseded/` (they are the parts on the robot until rev K is printed).

## Rev L: every nut in a pocket, no screw threaded into plastic, leg links in carbon-fibre ABS (2026-12-04, designed, NOT printed)

User, 2026-12-04: "take the most recent assembly make a new revision and run a materials change on some of the parts, i want the main linkages 105 111 and 104 to be made from chopped fiber abs ... and keep all other printed parts abs. I want you to recess all of the nuts in the part like you did with how the battery mount connects to the chassis so the nuts drop in and it is easier to assemble. and replace all tapped holes including but not limited to 106 and 107 with a recessed nut. run interference checks on all of this. update any mass differences between models".

Built by `build_revL_parts.ps1` (every pocket checked by its volume; log `build_revL_parts_log.txt` holds the last run only: 104, 105, 111, 107, 109, 110). Assembly `new_parts/walker assy revL.SLDASM` by `build_revL.ps1` (a copy of `walker assy revK.SLDASM`, which is kept unchanged; log `build_revL_log.txt`).

**Pockets:** M2 nut (204, 4.0 AF × 1.6) → hex 4.2 AF × 1.8 deep; M2.5 (208, 5.0 × 2.0) → 5.2 × 2.2; M3 (201, 5.5 × 2.4) → 5.7 × 2.6, the same clearance as the battery mount's floor pockets (5.7 AF).

**Materials:** ABS = SolidWorks' library ABS (1.02 g/cm³). **ABS-CF** = Inland 1.75 mm ABS-CF (Micro Center SKU 772244, mfr part ABS-CF175B1): material "ABS-CF Inland" in `analysis/cad/materials/team_abc.sldmat`, density **1.10 g/cm³, modulus 3.5 GPa: ASSUMED typical values**, the seller lists none. Weigh a printed link and correct the file. SolidWorks reads custom materials only from its own folders: the build copies the file to `C:\ProgramData\SOLIDWORKS\SOLIDWORKS 2026\Custom Materials\Team ABC.sldmat`. The seller's settings: 250–290 °C nozzle, 60 °C plate. Carbon fibre wears brass nozzles: print it with a hardened nozzle.

| Part no. | Rev | Part | SolidWorks file (`new_parts/`) | STL (`STL for printing/`) | Label |
|---|---|---|---|---|---|
| 101 | K | Chassis = 101-J + 4 M2 pockets in the side walls' **inner** faces for the hip-servo tab nuts (41 → 42.8 mm from the midline, 3.2 mm of wall left; 0.5 mm of wall between the front pocket and the servo window) + 4 M2.5 pockets **under the floor** in the Motor Carrier standoffs (2.2 deep). ABS. **Supersedes J** | `101-K arduino chassis nut pockets.SLDPRT` | `101-K arduino chassis nut pockets (print 1).STL` | "101 K" |
| 102 | G | Battery drop bracket = 102-F + 2 bosses (Ø9.6, 2.6 tall) on the plate's top face, each with an M3 pocket, for the 18650 holder's nuts. The plate is 3 mm: a pocket in it would leave 0.6 mm. ABS. **Supersedes F** | `102-G battery drop bracket nut bosses.SLDPRT` | `102-G battery drop bracket nut bosses (print 1).STL` | "102 G" |
| 104 | K | Thigh = 104-J + a **hex well** (4.2 AF, through the 8 mm hub rim to the plate) in place of each round horn-screw access hole, + an M2 pocket in the **outer** face at each knee-servo tab hole (3.2 mm of plate left). **ABS-CF.** **Supersedes J** | `104-K thigh linkage nut wells CF.SLDPRT` | `104-K thigh linkage nut wells CF (print 2).STL` | "104 K" |
| 105 | M | **Left** shin = 105-L + the two horn-screw hex wells. **ABS-CF.** **Supersedes L** | `105-M shin left nut wells CF.SLDPRT` | `105-M shin left nut wells CF (print 1).STL` | "105 M" |
| 111 | C | **Right** shin = 111-B + the two horn-screw hex wells. **ABS-CF.** **Supersedes B** | `111-C shin right nut wells CF.SLDPRT` | `111-C shin right nut wells CF (print 1).STL` | "111 C" |
| 106 | D | Hip support body, left = 106-C: the two Ø1.8 pilot holes (108's screws were threaded into them) opened to Ø2.4 and an M2 pocket cut **up into the arch from its underside** (the bearing pad) at each: the screw pulls the nut against the pocket's roof, and the nut sits 0.6 / 1.0 mm above the bearing face, clear of the thigh (changed 2026-12-05 from a pocket in the top face). ABS. **Supersedes C** | `106-D hip support body left nut pockets.SLDPRT` | `106-D hip support body left nut pockets (print 1).STL` | "106 D", 4 mm, on the front face (the print face), moved there 2026-12-05: on the upright's outer face its first digit ran into the servo-case window |
| 107 | D | Hip support body, right: the same on 107-C. ABS. **Supersedes C** | `107-D hip support body right nut pockets.SLDPRT` | `107-D hip support body right nut pockets (print 1).STL` | "107 D", on the front face, as 106-D |
| 109 | D | Knee support body, left: the same on 109-C, the pockets cut up into the arch from its **inner** face (the side facing the shin, 2.5 mm from it; nut 0.4 mm inside the face). ABS. **Supersedes C** | `109-D knee support body left nut pockets.SLDPRT` | `109-D knee support body left nut pockets (print 1).STL` | "109 D" |
| 110 | D | Knee support body, right: the same on 110-C. ABS. **Supersedes C** | `110-D knee support body right nut pockets.SLDPRT` | `110-D knee support body right nut pockets (print 1).STL` | "110 D" |

Unchanged: 103-C (its flat-head screws pass through) and 108-C / 108-D (clearance holes only). The STLs of 101-J, 102-F, 104-J, 105-L, 106-C, 107-C, 109-C, 110-C and 111-B are in `superseded/`. They are the parts on the robot until rev L is printed.

**Where each nut goes now (assembly order)**

- **Hip-servo tab screws (211, M2 × 12):** as before, heads on the hip body's foot plate. Each nut drops into its pocket in the chassis wall's inner face.
- **Motor Carrier screws (207):** as before, from the top. Each nut (208) sits in its pocket under the floor.
- **18650 holder screws (203):** as before. Each M3 nut drops into its boss on the bracket.
- **Horn screws (205, M2 × 8): turned round.** The screw now goes in from the **horn side**: the head sits on the horn arm, between the horn and the servo. The nut drops into the hex well in the link's rim and sits on the plate.
  - Order: horn into the link's pocket, nuts into the wells, screws through the horn from the pocket side, tighten. The well keeps the nut from turning, so no spanner is needed. Then fit the link and horn onto the spline.
- **Knee-servo tab screws (211, M2 × 12): turned round.** The head is on the knee body's foot plate. The nut drops into the pocket in the thigh's outer face.
- **Support-leg screws:** they no longer thread into the plastic. Each gets an **M2 nut (204), 8 more per robot**.
  - **Where the nut goes (since 2026-12-05):** in a pocket cut up into the support body's arch from the side away from 108's tongue: under the arch at the hip, in the inner face at the knee. The screw pulls the nut into the plastic, and the nut stays below the bearing face.
  - **Screw length:** at the hip the screws are now **M2 × 10 (206)**, 4 per robot, so they reach the nut. At the knee they stay M2 × 8 (205).
  - **Order:** fit the nut into its pocket before the body goes on the servo (the pocket faces the thigh / shin), then fit 108 and screw down into the nut.

**Hardware per robot now:** 204 M2 nut × **24** (was 16), 205 M2 × 8 × **12**, 206 M2 × 10 × **4** (108's screws at the hips), 211 × 8, 208 × 4, 201 × 4, the rest unchanged.

**Checks**

- **Assembly** (`build_revL_log.txt`): 94 components (rev K's 86 + 8 nuts); 0 mate errors.
  - No part moved except the hardware moved on purpose (42 moved or new, each within 0.0001 mm of where it was put).
  - No loose part; every moved or new part is locked to the body it rides on.
- **Interference: 9** (rev K: 17). The 8 that went away are 108's screws in the Ø1.8 pilot holes. The 9 left are all from rev K:
  - the feet's inward tabs overlapping with the legs straight down;
  - the XT30 envelope;
  - two Nano header seats;
  - the 4 horn screws in the servo splines, which are modelled solid;
  - one carrier screw touching the board.
  - No nut, pocket or turned screw interferes.
- **Joint swing** (`check_revK_fit.py --rev L`): no collision with the thigh swung −40° to +60° against 106-D and 108-C, or with the shin swung −70° to +20° against 109-D and 108-C. Smallest gaps are 0.15 to 0.20 mm, the same as rev K.

**The left leg in the assembly:** the team's assembly makes the left thigh, left shin and both left servos as a SolidWorks MirrorComponent of the right leg, so both legs had to carry the same part file. Now the left shin (105-M) and right shin (111-C) differ.
- **What `build_revL.ps1` did:** it takes the right shin out of `MirrorComponent1`, puts 105-M where the mirrored left shin was, and locks it to the left thigh.
- **Effect:** the left knee no longer follows the right knee when the right leg is posed. The left hip still follows.
- **Export gotcha:** SolidWorks' per-component STL export leaves out the mirrored components (the left thigh and both left servos). `fill_mirrored_stls.py` adds them to `cad/renders_revL/stl`:
  - the thigh from its print file and the assembly transform, checked on the right thigh to 0.000 mm;
  - the servos as reflections of the right ones.

**Masses**

SolidWorks, solid material:

| Part | Rev K | Rev L |
|---|---|---|
| Chassis 101 | 79.9 | 79.7 |
| Bracket 102 | 9.5 | 9.8 |
| Thigh 104, each | 34.2 (ABS) | 37.2 (ABS-CF) |
| Shin 105 / 111, each | 72.6 (ABS) | 78.6 (ABS-CF) |
| Hip body 106 / 107, each | 6.3 | 6.25 |
| Knee body 109 / 110, each | 7.4 | 7.3 |

The 8 new nuts add 1.0 g. In all, the printed parts plus nuts are about **+19 g as solid parts**.

**Simulation:**
- `make_revL_masses.py` writes `revL_masses.m` from `cad/renders_revL/stl` (`export_revL_stls.ps1` + `fill_mirrored_stls.py`). It uses the sim's fill factors (0.85 thighs, 0.70 shins), ABS 1.04 and ABS-CF 1.10 g/cm³.
- Rev L adds 112.0 g to the sim's base model, against 100.9 g for rev K: **+11.1 g**. Thighs are +2.2 g each, shins +3.2 g each, the torso +0.4 g.
- Planning model **`results_physics/model_revL`** (`physics_tipover_sim('modelout', ...)` with the robot's options: `revC`, `revCLight`, `revE`, `revG`, `battDrop` 70, `addMass` `revL_masses()`, `tabShiftMM` −4 for the shins' shifted tab):
  - torso 248.7, thighs 60.7, shins 56.6, **total 483.3 g** after the 2026-12-05 nut change (`model_revK`: 248.1 / 58.6 / 53.4 / 472.0);
  - tabs L −26.9..14.7, R −27.3..14.8 mm.
- Use `'addMass', revL_masses()` and `--model model_revL` for sims of rev L. The gaits and gains on the robot were tuned on rev K masses: not re-checked.
