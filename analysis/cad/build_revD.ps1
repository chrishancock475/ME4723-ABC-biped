# build_revD.ps1 - assembly revision D: lightened rev C chassis + 18650 holder on a printed DROP BRACKET that puts the
# battery centre 110 mm below the hip axis (the configuration that walks in the simulation with LQR lqrInDeg 4).
# New parts (new_parts\):
#   "battery drop bracket.SLDPRT" (print, ABS): 20 x 26 x 3 mm flange against the floor underside, two 20 x 2 mm
#     struts 61 mm long at Z +-10..12 (the gap between them leaves room for both nuts), 70 x 22 x 3 mm platform;
#     3.4 mm holes in the flange and platform centres. Frame: Y 0 = flange top, everything below.
#   "M3x12 pan head screw.SLDPRT": head 5.5 x 2.5 mm above Y 0, shank 12 mm below.
# Reused: "arduino chassis revC light", "kit 18650 holder screw mount" (+ its M3x10 countersunk screw), "M3 hex nut" x2.
# Joints: top  - M3x12 pan head from inside the chassis down through the floor centre hole and the flange, nut under it;
#         bottom - holder (turned fore-aft) screwed up through the platform with its countersunk M3x10, nut on top.
# Writes only new files in new_parts\ (rev C / rev C light assemblies and the team folder are not touched).
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
Add-Type -ReferencedAssemblies $refs -TypeDefinition @"
using System; using SolidWorks.Interop.sldworks;
public static class CompPosD {
  public static double[] Of(ModelDoc2 doc, string name) {
    foreach (object o in (object[])((AssemblyDoc)doc).GetComponents(true)) {
      Component2 c = (Component2)o; if (c.Name2 != name) continue;
      double[] t = (double[])c.Transform2.ArrayData; return new double[] { t[9] * 1000, t[10] * 1000, t[11] * 1000 };
    }
    return null;
  }
}
"@
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$team = "C:\Users\drago\Documents\capstone 3d printed parts"
$br = Join-Path $np "battery drop bracket.SLDPRT"
$pan = Join-Path $np "M3x12 pan head screw.SLDPRT"
$nut = Join-Path $np "M3 hex nut.SLDPRT"
$asmSrc = Join-Path $np "walker assy revC light.SLDASM"
$asm = Join-Path $np "walker assy revD.SLDASM"
function mm([double[]]$v) { ,($v | ForEach-Object { $_ / 1000.0 }) }
$STRUT = 61.0; $tFl = 3.0; $tPl = 3.0
$teamBefore = (Get-ChildItem $team -Recurse -File | Measure-Object LastWriteTime -Maximum).Maximum
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  # ---------------- bracket (platform first: the first feature needs no merge check)
  $log += [SwBuild]::NewPartFile($br); $d = [SwTools]::OpenEditable($br)
  $yTopPl = -($tFl + $STRUT); $yBotPl = $yTopPl - $tPl
  $log += [SwBuild]::PolyExtrudeM($d, (mm @(-11, -35, 11, -35, 11, 35, -11, 35)), $yTopPl / 1000, $yBotPl / 1000, "Platform", $true)
  $log += [SwBuild]::RectsTop($d, (mm @(-10, -13, 10, 13)), $tFl / 1000, $true, "Flange")
  $log += [SwBuild]::RectsTop($d, (mm @(-10, 10, 10, 12,  -10, -12, 10, -10)), ($tFl + $STRUT) / 1000, $true, "Struts")
  $log += [SwBuild]::HolesThrough($d, (mm @(0, 0, 3.4)), "M3 holes")
  $log += [SwBuild]::SetAbs($d)
  $log += "BRACKET: " + [SwBuild]::ComOf($d) + " | " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "drop_bracket")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "drop_bracket.stl"))
  [SwBuild]::Close($d)
  # ---------------- M3 x 12 pan head
  $log += [SwBuild]::NewPartFile($pan); $d = [SwTools]::OpenEditable($pan)
  $log += [SwBuild]::CirclesTop($d, (mm @(0, 0, 1.5)), 0.012, $true, "Shank")
  $log += [SwBuild]::CirclesTop($d, (mm @(0, 0, 2.75)), 0.0025, $false, "Head")
  $log += "PAN SCREW: " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d); [SwBuild]::Close($d)

  # ---------------- assembly rev D
  Copy-Item $asmSrc $asm -Force
  $a = [SwTools]::OpenEditable($asm)
  $o = [CompPosD]::Of($a, "arduino chassis revC light-1"); $X0 = $o[0]; $Y0 = $o[1]; $Z0 = $o[2]
  $log += "chassis origin ($('{0:F3}' -f $X0), $('{0:F3}' -f $Y0), $('{0:F3}' -f $Z0)) mm"
  $I = [double[]]@(1, 0, 0, 0, 1, 0, 0, 0, 1); $Ry = [double[]]@(0, 0, 1, 0, 1, 0, -1, 0, 0)   # holder turned fore-aft
  $P = { param($y) $y / 1000 }
  $yFloorBot = $Y0 - 5.0
  $yPlBot = $yFloorBot - $tFl - $STRUT - $tPl; $yPlTop = $yPlBot + $tPl
  $log += [SwBuild]::Add($a, $br, $X0 / 1000, ($yFloorBot - 30) / 1000, $Z0 / 1000)
  $log += [SwBuild]::Place($a, "battery drop bracket-1", $I, $X0 / 1000, $yFloorBot / 1000, $Z0 / 1000)
  $log += [SwBuild]::Place($a, "kit 18650 holder screw mount-1", $Ry, $X0 / 1000, $yPlBot / 1000, $Z0 / 1000)
  $log += [SwBuild]::Place($a, "M3x10 flat head screw-1", $I, $X0 / 1000, ($yPlBot - 1.5) / 1000, $Z0 / 1000)
  $log += [SwBuild]::Place($a, "M3 hex nut-1", $I, $X0 / 1000, $yPlTop / 1000, $Z0 / 1000)
  $log += [SwBuild]::Add($a, $pan, $X0 / 1000, ($Y0 - 3) / 1000, $Z0 / 1000)
  $log += [SwBuild]::Place($a, "M3x12 pan head screw-1", $I, $X0 / 1000, $Y0 / 1000, $Z0 / 1000)
  $log += [SwBuild]::Add($a, $nut, $X0 / 1000, ($yFloorBot - 10) / 1000, $Z0 / 1000)
  $log += [SwBuild]::Place($a, "M3 hex nut-2", $I, $X0 / 1000, ($yFloorBot - $tFl - 2.4) / 1000, $Z0 / 1000)
  $hip = 910.61
  $log += "holder base top Y $('{0:F1}' -f $yPlBot) (battery centre about $('{0:F1}' -f ($yPlBot - 9.9)), $('{0:F1}' -f ($hip - ($yPlBot - 9.9))) mm below the hip); platform top $('{0:F1}' -f $yPlTop); lower screw tip $('{0:F1}' -f ($yPlBot - 1.5 + 10)); upper nut $('{0:F1}' -f ($yFloorBot - $tFl - 2.4))..$('{0:F1}' -f ($yFloorBot - $tFl)), upper screw tip $('{0:F1}' -f ($Y0 - 12))"
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwTools]::ExportViews($a, $np, "assembly_revD")
  $log += [SwBuild]::SaveAs($a, $asm)
  [SwTools]::CloseAll()
  $log += [SwTools]::ExportStlFine($br, (Join-Path $root "STL for printing\battery drop bracket (print 1).stl"))
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$teamAfter = (Get-ChildItem $team -Recurse -File | Measure-Object LastWriteTime -Maximum).Maximum
$log += "team folder newest file: before $teamBefore, after $teamAfter"
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "build_revD_log.txt")
