# build_chassis_revC.ps1 - battery held by ONE M3 screw through the centre of its holder, on the team's
# closed-floor chassis (no pin-relief window). Writes only copies in new_parts\ (the team folder is only read):
#  1. "arduino chassis revC battery screw.SLDPRT" = the team's "arduino chassis" with
#     - the 4 corner screw standoffs (7.4 x 7.4 mm pads, M2.5 holes at +-37.3, +-22.3) raised from 2 mm to PAD_TOP mm,
#       so the Motor Carrier's through-hole pin tails (4.4 mm below the board) clear the solid floor;
#     - a 3.4 mm clearance hole in the centre of the floor for the battery screw.
#  2. "kit 18650 holder screw mount.SLDPRT": 18650 holder (68 x 21 mm, 1.5 mm base, end walls, cell) modelled in its
#     mounted position (base on top against the floor underside, cell hanging below), 90 deg countersunk M3 hole in
#     the centre of the base. (The kit holder replaces the old solid "simplified" block.)
#  3. "M3x10 flat head screw.SLDPRT" and "M3 hex nut.SLDPRT".
#  4. "walker assy revC battery screw.SLDASM": copy of "walker assy opt ABS.SLDASM" with the chassis and holder
#     swapped, boards raised onto the taller standoffs, screw + nut added; mates, interference, views, save.
# Chassis local (mm): X lateral, Y up (floor -5..0, Top Plane = floor top), Z fore-aft. Assembly: chassis origin at
# (687.9, 882.5, 1303.2) mm.
param([double]$PAD_TOP = 6.0)
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
Add-Type -ReferencedAssemblies $refs -TypeDefinition @"
using System; using SolidWorks.Interop.sldworks;
public static class CompPos {
  // translation (mm) and rotation (text) of a component's transform
  public static object[] Of(ModelDoc2 doc, string name) {
    foreach (object o in (object[])((AssemblyDoc)doc).GetComponents(true)) {
      Component2 c = (Component2)o; if (c.Name2 != name) continue;
      double[] t = (double[])c.Transform2.ArrayData;
      return new object[] { t[9] * 1000, t[10] * 1000, t[11] * 1000,
        String.Format("[{0:F3} {1:F3} {2:F3}; {3:F3} {4:F3} {5:F3}; {6:F3} {7:F3} {8:F3}]", t[0], t[1], t[2], t[3], t[4], t[5], t[6], t[7], t[8]) };
    }
    return null;
  }
}
"@
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$team = "C:\Users\drago\Documents\capstone 3d printed parts"
$srcCh = Join-Path $team "arduino chassis.SLDPRT"
$ch = Join-Path $np "arduino chassis revC battery screw.SLDPRT"
$hold = Join-Path $np "kit 18650 holder screw mount.SLDPRT"
$scr = Join-Path $np "M3x10 flat head screw.SLDPRT"
$nut = Join-Path $np "M3 hex nut.SLDPRT"
$asmSrc = Join-Path $np "walker assy opt ABS.SLDASM"
$asm = Join-Path $np "walker assy revC battery screw.SLDASM"
function mm([double[]]$v) { ,($v | ForEach-Object { $_ / 1000.0 }) }
$teamBefore = (Get-ChildItem $team -Recurse -File | Measure-Object LastWriteTime -Maximum).Maximum
$X0 = 687.9; $Y0 = 882.5; $Z0 = 1303.2                  # chassis origin in the assembly (floor top, centre)
$log = @("PAD_TOP = $PAD_TOP mm (team pads: 2.0 mm)")
[SwTools]::Connect($false) | Out-Null
try {
  # ---------------- 1. chassis rev C
  Copy-Item $srcCh $ch -Force
  $d = [SwTools]::OpenEditable($ch)
  $log += "chassis before: " + [SwBuild]::Report($d)
  # the 4 pads extruded from the floor top (Top Plane) up to PAD_TOP and merged; this refills their M2.5 holes,
  # which are cut again below. The raised part starts at |X| 35.3 instead of the team pad's 33.6: the carrier's
  # corner header pin tails hang 2.6 mm below the board at |X| 33.6..34.8 (found by the interference check), so
  # they keep 0.5 mm clearance. The team's 2 mm pad stays full width underneath.
  $log += [SwBuild]::RectsTop($d, (mm @(35.3, 18.6, 41, 26,  -41, 18.6, -35.3, 26,  35.3, -26, 41, -18.6,  -41, -26, -35.3, -18.6)), $PAD_TOP / 1000, $false, "Standoffs raised")
  $log += [SwBuild]::HolesThrough($d, (mm @(37.3, 22.3, 2.5,  -37.3, 22.3, 2.5,  37.3, -22.3, 2.5,  -37.3, -22.3, 2.5)), "Standoff holes M2.5")
  $log += [SwBuild]::HolesThrough($d, (mm @(0, 0, 3.4)), "Battery screw hole M3")
  $log += [SwBuild]::SetAbs($d)
  $log += "CHASSIS revC: " + [SwBuild]::ComOf($d) + " | " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "chassis_revC")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "chassis_revC.stl"))
  [SwBuild]::Close($d)

  # ---------------- 2. 18650 holder, mounted orientation (base top face = Y 0, everything below)
  $log += [SwBuild]::NewPartFile($hold); $d = [SwTools]::OpenEditable($hold)
  $log += [SwBuild]::RectsTop($d, (mm @(-34, -10.5, 34, 10.5)), 0.0015, $true, "Base")
  $log += [SwBuild]::RectsTop($d, (mm @(-34, -10.5, -32.5, 10.5,  32.5, -10.5, 34, 10.5)), 0.015, $true, "End walls")
  $log += [SwBuild]::CylinderX($d, -0.0106, 0, 0.0092, 0.065, "18650 cell")
  $log += [SwBuild]::ConeCutDownTop($d, 0, 0, 0.0017, 0.0015, 45, "Countersunk M3 hole")
  $log += "HOLDER: " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "holder_screw")
  [SwBuild]::Close($d)

  # ---------------- 3. M3 x 10 flat head (90 deg) screw: head face at Y 0, shank up; and M3 nut (5.5 AF x 2.4)
  $log += [SwBuild]::NewPartFile($scr); $d = [SwTools]::OpenEditable($scr)
  $log += [SwBuild]::ConeUpTop($d, 0, 0, 0.0030, 0.0015, 45, $false, "Head")
  $log += [SwBuild]::PolyExtrudeM($d, (mm (0..23 | ForEach-Object { $a = $_ * [Math]::PI / 12; 1.5 * [Math]::Cos($a); 1.5 * [Math]::Sin($a) })), 0.0, 0.010, "Shank", $true)
  $log += "SCREW: " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d); [SwBuild]::Close($d)
  $log += [SwBuild]::NewPartFile($nut); $d = [SwTools]::OpenEditable($nut)
  $hex = mm (0..5 | ForEach-Object { $a = $_ * [Math]::PI / 3; 3.175 * [Math]::Cos($a); 3.175 * [Math]::Sin($a) })
  $log += [SwBuild]::PolyExtrudeM($d, $hex, 0.0, 0.0024, "Hex", $false)
  $log += [SwBuild]::HolesThrough($d, (mm @(0, 0, 3.0)), "Bore")
  $log += "NUT: " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d); [SwBuild]::Close($d)

  # ---------------- 4. assembly copy
  Copy-Item $asmSrc $asm -Force
  $a = [SwTools]::OpenEditable($asm)
  $log += [SwBuild]::Replace($a, "arduino chassis revB board inside-1", $ch)
  $log += [SwBuild]::Replace($a, "kit 18650 in holder (simplified)-1", $hold)
  # exact chassis origin in the assembly (the floor hole, holder, screw and nut are placed relative to it)
  $t = [CompPos]::Of($a, "arduino chassis revC battery screw-1")
  if ($t) { $X0 = $t[0]; $Y0 = $t[1]; $Z0 = $t[2] }
  $log += "chassis origin in the assembly: ($('{0:F3}' -f $X0), $('{0:F3}' -f $Y0), $('{0:F3}' -f $Z0)) mm, rotation " + $t[3]
  $I = [double[]]@(1, 0, 0, 0, 1, 0, 0, 0, 1); $flip = [double[]]@(1, 0, 0, 0, -1, 0, 0, 0, -1)
  $carrierY = $Y0 + $PAD_TOP + 1.6; $nanoY = $carrierY + 9.0 + 0.3 + 2.5 + 1.6
  $log += [SwBuild]::Place($a, "Arduino Nano Motor Carrier ABX00041-1", $flip, $X0 / 1000, $carrierY / 1000, $Z0 / 1000)
  $log += [SwBuild]::Place($a, "Arduino Nano 33 IoT ABX00027-1", $flip, ($X0 - 0.5) / 1000, $nanoY / 1000, $Z0 / 1000)
  $log += [SwBuild]::Place($a, "kit 18650 holder screw mount-1", $I, $X0 / 1000, ($Y0 - 5.0) / 1000, $Z0 / 1000)
  $log += [SwBuild]::Add($a, $scr, $X0 / 1000, ($Y0 - 5.0) / 1000, $Z0 / 1000)
  $log += [SwBuild]::Place($a, "M3x10 flat head screw-1", $I, $X0 / 1000, ($Y0 - 6.5) / 1000, $Z0 / 1000)
  $log += [SwBuild]::Add($a, $nut, $X0 / 1000, ($Y0 + 2) / 1000, $Z0 / 1000)
  $log += [SwBuild]::Place($a, "M3 hex nut-1", $I, $X0 / 1000, $Y0 / 1000, $Z0 / 1000)
  $log += "board bottom on the standoffs at Y $($Y0 + $PAD_TOP) mm (pin tails to $($Y0 + $PAD_TOP - 4.4)); floor top $Y0; nut top $($Y0 + 2.4); screw tip $($Y0 - 6.5 + 10)"
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwTools]::ExportViews($a, $np, "assembly_revC")
  $log += [SwBuild]::SaveAs($a, $asm)
  [SwTools]::CloseAll()
  $log += [SwTools]::ExportStlFine($ch, (Join-Path $root "STL for printing\arduino chassis revC battery screw (print 1).stl"))
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$teamAfter = (Get-ChildItem $team -Recurse -File | Measure-Object LastWriteTime -Maximum).Maximum
$log += "team folder newest file: before $teamBefore, after $teamAfter"
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "build_chassis_revC_log.txt")
