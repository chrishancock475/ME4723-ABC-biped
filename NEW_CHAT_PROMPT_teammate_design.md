# Prompt for a new chat: analyse a teammate's biped design

How to use: start a new Claude Code session **in the folder `C:\Users\drago\Documents\ME4723 Biped Analysis`**
(so it can reuse the scripts), fill in the three <...> fields, and paste everything below the line.

---

I'm on Team ABC (ME 4723 mechanical engineering capstone). We are designing a 4-DOF educational bipedal robot
(hip + knee pitch per leg) based on the Arduino Engineering Kit Rev 2. A previous session analysed MY design;
everything it produced is in this folder. Now I want the **same analysis for my teammate's design**, so the
team can compare the two.

**Teammate's design**
- Designer: <TEAMMATE NAME>
- CAD folder: <FULL PATH TO THEIR SOLIDWORKS FOLDER>
- Main assembly: <ASSEMBLY FILE NAME.SLDASM>

**Ground rules**
1. Treat the teammate's CAD folder as **read-only**. Open their files read-only through the SolidWorks API and
   write nothing there. Check their file dates before and after every SolidWorks run.
2. Run SolidWorks **hidden** (not visible) and close it when done. Only edit **copies** you make in this project.
3. Put all outputs for this design in a new subfolder: `designs/<teammate name>/` (keep my results untouched).
4. Ask me before downloading anything, before any long multi-step change to the assembly, and when a design
   decision is genuinely mine to make. Otherwise work through it and keep me updated in short lines.
5. Keep explanations plain; I'm a student using Claude Code.

**Reuse what already exists (read these first)**
- `analysis/PROJECT_PLAN.html` (Rev B plan), and the group summary doc
  https://claude.ai/artifact/5qNHsbR2L5mmobS664L36R. They show the expected analysis and level of detail.
- `analysis/biped_rocker_analysis.m`: gait, inverse kinematics, ZMP, joint torque, servo selection, current,
  battery, disturbance limits, viewer data. Its `cfg` struct overrides the inputs; Gait B (smooth) is the
  default. It assumes rocker feet with R = L1 + L2; if the teammate's feet are different (flat, a different
  radius, an ankle), adapt the kinematics instead of forcing it.
- `analysis/optimize_links.m`: minimum-mass sizing of link plates (safety factors + sideways-stiffness limit).
- `analysis/voxel_fea.m`: 3D voxel FEA from STL files (SolidWorks Simulation is NOT licensed on this PC).
- `analysis/smoothness_check.m`: servo speed, acceleration and jerk of a gait.
- `analysis/cad/SwTools.cs`, `SwBuild.cs`: SolidWorks API helpers (read-only inspection, mass properties,
  hole/pivot finding, STL and image export, building features, replacing and placing components, interference
  checks). The `*.ps1` scripts show how to call them from PowerShell.
- `analysis/viewer_rocker_template.html` + `analysis/build_viewer_rocker.ps1`: the 3D walking viewer.
- `analysis/cad/new_parts/`: kit electronics models (Arduino Nano 33 IoT ABX00027 and Nano Motor Carrier
  ABX00041, built from Arduino's official board files; the Motor Carrier holes, 74.6 x 44.6 mm, are verified
  against the real board) and the 18650 holder.

**What to do**
1. Inspect the teammate's CAD read-only: list parts and assemblies; get link lengths and pivot positions from
   hole and shaft geometry; get foot and sole shape, servo type and mounting, chassis size, leg spacing,
   materials (assign ABS if none), and assembly placements. Export part STLs (in mm, part coordinates) and
   images. List every assumption.
2. Same assumptions as my design so the comparison is fair:
   - printed ABS (1.04 g/cm3; E 1.8 GPa; 30 MPa along layers, ~12 MPa across);
   - kit electronics (Nano 33 IoT 5 g, Motor Carrier 35 g, 18650 cell ~41 g + holder, 6 V boost);
   - servo candidates as in the script, starting with the kit-class micro and the TowerPro MG92B;
   - safety factors: 3.3 walking, 2.0 footfall, 1.5 servo stall, 1.2 fall;
   - allowable servo torque = stall / 2.28, RMS torque <= 0.3 x stall;
   - nominal gait 50 mm steps at 1.6 s per step, plus a brisk 1.3 s case.
3. Gait and motion analysis: kinematics, a feasible smooth gait (check floor and foot clearance), COM/ZMP
   check in the sagittal AND frontal planes (pitch-only legs cannot shift sideways, so check single-support
   balance), and servo speed/acceleration.
4. Torque per joint over the gait cycle; pick the lightest servo that passes; current per motor and total;
   battery life on the kit 18650.
5. Structure: FEA plan and voxel FEA of the printed load-bearing parts. If worthwhile, a minimum-mass,
   stiffness-limited optimization like mine, built as COPIES in SolidWorks.
6. Place the kit electronics in a COPY of their assembly and run an interference check.
7. Disturbance rejection limits (passive and with one step) against the spec (8-15 deg tilt, 0.3-0.6 BW push).
8. Deliverables, in `designs/<teammate name>/`:
   - a short plan or report (Word .docx via HTML -> Word, as before);
   - a **side-by-side comparison table** against my design: mass, height, sideways and fore-aft balance
     margins, peak torques and margins, servo choice, current, battery life, minimum FoS, sideways stiffness,
     part count and print volume, push-recovery limits, and open risks;
   - STLs of the printed parts and a 3D viewer page (a new artifact, not the existing one).

**Lessons from the first session (save time)**
- No Python or Node on this PC. Use MATLAB R2024a (`matlab -batch`), PowerShell, and the SolidWorks API
  through Add-Type C# (old C# 5: no `out var`, no pattern matching; strip duplicate `using` lines when
  joining source files).
- SolidWorks 2026: Top Plane sketch y = -model z; "down" extrudes go -Y. `AddComponent5` places the part's
  BOUNDING-BOX CENTRE at the given point, and the part must be opened first. `ReplaceComponents2` won't
  swap in a part with the same file name; use `ReplaceReferencedDocument` on the closed assembly. Set STL
  export to "don't translate to positive space", binary, mm, fine quality, and restore the user's settings.
- Rocker feet with R = L1 + L2: the swing knee must never straighten mid-swing (the rocker would hit the
  floor). Both feet touch under the hip in double support, so foot tabs that cross the midline must not
  overlap in x.
- Watch for zero/garbage records, loose voxel islands (keep the largest connected solid), and loads
  landing in empty CAD windows.
