# Part register

Every part and STL gets a part number and a rev. The label `<number> <rev>` is engraved on the part, 0.6 mm deep in Arial bold, so it can be read on the printed part. File names start with `<number>-<rev>`. A new rev bumps the letter, re-engraves the label and adds a row here. Numbers are never reused.

The labels are added by `label_revG.ps1`, using `SwBuild.EngraveText`. Face-sketch text can only run along the face sketch's x axis; EngraveText reports that axis if the direction is wrong.

## Current (print these)

| Part no. | Rev | Part | SolidWorks file (`new_parts/`) | STL (`STL for printing/`) | Label |
|---|---|---|---|---|---|
| 101 | H | Arduino chassis, USB hole on the +X wall | `101-H arduino chassis revH usb.SLDPRT` | `101-H arduino chassis revH usb (print 1).STL` | "101 H", 6 mm tall, on the outer face of the +Z wall, below the window (Y −8..−2) |
| 102 | F | Battery drop bracket, 70 mm (v6) | `102-F battery drop bracket v6 70mm.SLDPRT` | `102-F battery drop bracket v6 70mm (print 1).STL` | "102 F", 4 mm tall, under the long plate, beside the +X screw (X 14..28, Z 4.5..8.5) |

| 103 | C | 18650 holder, screw mount (v3) | `103-C kit 18650 holder screw mount v3.SLDPRT` | `103-C kit 18650 holder screw mount v3 (print 1).STL` | "103 C", 3.5 mm tall, on the +X end wall; only 0.4 mm deep because the wall is 1.5 mm |
| 104 | B | Thigh linkage (print 2) | `104-B thigh linkage opt.SLDPRT` | `104-B thigh linkage opt (print 2).STL` | "104 B", 4.5 mm tall, on the flat face (Y 5) between the servo-window screw hole and the neck cut-outs (Z 23..28), reading across the link |
| 105 | B | Shin and foot (print 2) | `105-B shin and foot ch5 opt fillets.SLDPRT` | `105-B shin and foot ch5 opt fillets (print 2).STL` | "105 B", 5 mm tall, centred on the foot's flat side face (Y 15, Z 5..10), not on the sole |

`walker assy revG.SLDASM` uses all five numbered parts (0 mate errors). Each thigh and shin label faces outward on one leg and inward on the other, because both legs use the same part.

For the thigh and shin, rev A is the team's original part; the `opt` versions are B.

Relabel some or all parts with `label_revG.ps1 -Only 103,104`. It rebuilds the numbered copies from the unnumbered sources.

## Rev history

- **101 chassis:** B board inside → C battery screw → C light → G USB → H USB (rev D–F assemblies used C light).
  - **G** (superseded 2026-11-20) had the USB hole on the −X wall: the CAD Nano's port faces −X, but on the real robot it faces +X.
  - **H** (`build_revH.ps1`) moves the same 12.5 × 9.5 mm hole to the +X wall (Y 10.6..20.1, Z ±6.25). The XT30 floor opening is unchanged. The left hip servo's underside is at Y 22.0 and the left thigh at X +60, mirroring the −X side.
- **102 bracket:** v1 = A, v2 = B, v3 = C, v4 = D, v5 70 mm = E, v6 70 mm = F. Only F is labelled.
- The unlabelled STLs of all five parts, and the 101-G STL, are in `STL for printing/superseded`. The unnumbered SLDPRTs in `new_parts/` are the `build_revG.ps1` outputs that `label_revG.ps1` copies from: don't print them.
