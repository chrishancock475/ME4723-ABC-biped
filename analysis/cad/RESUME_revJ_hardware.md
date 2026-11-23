**DONE 2026-11-23 18:40.** The mate warning is fixed (`fix_revJ_mate.ps1`, 0 mate errors) and the renders are in `renders_revJ/`. The old STLs are moved to `superseded/` and `PART_REGISTER.md` has the hardware table and quantities. Kept below as the record.

# Resume note: full hardware assembly (rev J), 2026-11-23

**Request:** complete the assembly with all screws and nuts. Each joint uses a servo horn in the link's horn pocket, a hole drilled through the horn, and a screw + nut.

**User decisions (2026-11-23):**
- **Horn joints:** M2 screw + nut through each horn arm. Enlarge the link holes in the CAD as new revs.
- **Hip-servo tabs and Motor Carrier:** screw + nut too, with chassis holes enlarged (new chassis rev).

## Done (script `build_revJ_hardware.ps1`, log `build_revJ_hardware_log.txt`)

- **Hardware parts** in `new_parts/`:
  - 201-A M3 nut, 202-A M3x8 SHCS and 203-A M3x10 FH (renamed copies of the battery-mount parts);
  - 204-A M2 nut;
  - 205-A M2x8 pan (horn arms);
  - 206-A M2x10 pan (knee and hip servo tabs);
  - 207-A M2.5x16 pan (carrier);
  - 208-A M2.5 nut;
  - 209-A M2x4 horn screw (into the spline);
  - 210-A servo horn, double arm, the pocket shape, drilled Ø2.2 at ±13.5 mm.
- **New revs:**
  - **101-J chassis:** hip tab holes 1.6 → 2.4, carrier standoff holes 2.5 → 2.9; relabelled "101 J".
  - **104-C thigh:** outer horn holes 1.5 → 2.2, knee tab holes 2.0 → 2.4; loose Ø6x5 peg body (from the team original) deleted; "104 C".
  - **105-C shin:** outer horn holes 1.5 → 2.2; "105 C".
- **`walker assy revJ.SLDASM`** (a copy of rev G; rev G is unchanged):
  - per joint ×4: 1 horn, 1 horn screw, 2 M2x8 + 2 M2 nuts;
  - knee servo tabs: 4 M2x10 + nuts;
  - hip servo tabs: 4 M2x10 + nuts inside the walls;
  - carrier: 4 M2.5x16 + nuts under the floor;
  - 0 mate errors.
- **Only the outer horn holes (±13.5 mm) are used:** the inner ±6 mm holes have no room for a nut (the servo top is 1 mm from the link).
- **First run's interferences:**
  - Expected: horn screw into the solid servo spline, 4 × 0.004 cm³.
  - Old: feet overlap, XT30, Nano seats.
  - Thigh peg vs knee servo 0.141 cm³: now removed.
  - Many 0.000 cm³ horn/pocket slivers: the horn is now 0.05 mm smaller.

## Rerun result (finished)

- **No FAILED or ERROR.** The peg was deleted (141.4 mm³); 104-C now has 1 body.
- **Interferences:** only the expected and old ones remain:
  - the 4 horn screws in the splines (0.004 cm³ each);
  - the old ones: the feet, the XT30 and the Nano seats;
  - one zero-volume contact between a carrier screw head and the board.
  - The horn slivers are gone.
- **NEW: 1 mate warning,** "Concentric2 code 48". It is most likely the knee mate that referenced the deleted peg's cylinder.
  - Fix: re-mate it to the knee-axis hole or the horn hub, or keep the peg.
  - The components are not moved: they are placed by transform.
  - Check which components it joins first.

## To do on resume

1. Read `build_revJ_hardware_log.txt` from the rerun (started about 16:20):
   - check there is no FAILED/ERROR;
   - check that the peg removal is logged;
   - check the remaining interferences are only the expected ones.
2. Render a close view of the joints and the carrier screws, and check the assembly pictures (`new_parts/assembly_revJ_*.png`; the SolidWorks zoom-to-fit is too small).
3. Move `101-H`, `104-B` and `105-B` STLs to `STL for printing/superseded`. The new STLs are already exported as `101-J ... (print 1)`, `104-C ... (print 2)` and `105-C ... (print 2)`.
4. Update `PART_REGISTER.md`: the 101-J/104-C/105-C rows, a hardware table (201–210 with quantities), and the rev history.
5. Update memory, then give the user a summary with a parts list (BOM).

## BOM

**Bought hardware (new):**

| Qty | Part |
|---|---|
| 16 | M2 hex nut |
| 8 | M2x8 pan head screw |
| 8 | M2x10 pan head screw |
| 4 | M2.5x16 pan head screw |
| 4 | M2.5 hex nut |
| 4 | horn screw |
| 4 | double-arm horn |

**Existing battery-mount hardware:** 2 M3x8 SHCS + 2 M3 nuts, and 2 M3x10 FH + 2 M3 nuts.
