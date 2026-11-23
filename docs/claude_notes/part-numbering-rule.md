---
name: part-numbering-rule
description: "Every SolidWorks part and STL I make gets a part number + rev, engraved on the part so it's readable after printing"
metadata:
  node_type: memory
  type: feedback
  originSessionId: 0b582d4c-4453-4db8-a837-e331eda6c03c
  modified: 2026-11-20T19:51:16.653Z
---

Rule from the user (2026-11-20): assign a part number and rev to every SolidWorks part and STL, and put that part number + rev ON the part (engraved/embossed text) so it is visible on the printed part.

**Why:** the user can't tell which rev a printed part is once it's off the printer.

**How to apply:**
- Keep the register in analysis/cad/PART_REGISTER.md (number, name, rev, file, STL, where the label is).
- The SLDPRT and STL file names carry the number and rev; the label text is "<number> <rev>".
- Engrave the label on a face that stays visible after assembly and doesn't mate or carry load. Make it ≥ 4 mm tall and 0.6 mm deep so FDM prints it.
- Every new rev bumps the rev letter, updates the label, and adds a row to the register. Never reuse a number.
- Tooling: analysis/cad/label_revG.ps1 + SwBuild.EngraveText. Face-sketch text only runs along the face sketch's x axis (Escapement rotation is unreliable); mirroring and flipping are handled by the BackWards/UpsideDown flags. Always check the exported view image.
- As of 2026-11-23 the current print parts are 101-J chassis, 102-F bracket, 103-C holder, 104-C thigh, 105-C shin+foot (101-J/104-C/105-C labelled by build_revJ_hardware.ps1). Bought hardware is numbered 201-210 (rev A, not engraved), listed in PART_REGISTER.md with quantities.
- TextFormat.UpsideDown is ignored on face sketches, so the text runs along the face's own +sketch x. Map the free flat area first (a scratch face-map probe), since labels can land on holes or edges.
- Related: [[abc-biped-cad-state]]
