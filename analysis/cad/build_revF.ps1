# build_revF.ps1 - assembly revision F: rev E with battery drop bracket v5 = v4 with 21 mm struts (61 in v4), so the
# battery centre sits 70 mm below the hip instead of 110 (battery_drop_gaits.md: the swing foot's tab then passes under
# the holder; walks in the sim with gait results_bz_70 + LQR 3).
#   - same plates (long 64 x 24 x 3, small 20 x 45 x 3), struts (Z +-8..10, 20 wide), gussets and holes as v4;
#   - no strut windows (the strut between the gussets is only 13 mm long).
# Frame: Y 0 = long plate top (against the chassis floor), everything below. New files only.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$br4 = Join-Path $np "battery drop bracket v4.SLDPRT"
$br5 = Join-Path $np "battery drop bracket v5 70mm.SLDPRT"
$asmE = Join-Path $np "walker assy revE.SLDASM"
$asmF = Join-Path $np "walker assy revF.SLDASM"
function mm([double[]]$v) { ,($v | ForEach-Object { $_ / 1000.0 }) }
$STRUT = 21.0; $tTop = 3.0; $tBot = 3.0; $Z1 = 8.0; $Z2 = 10.0
$yA = -($tTop + $STRUT); $yB = $yA - $tBot                     # small plate Y -24..-27
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  $d = [SwTools]::OpenReadOnly($br4); $log += "v4: " + [SwBuild]::ComOf($d) + " | " + [SwBuild]::Report($d); [SwTools]::CloseAll()

  $log += [SwBuild]::NewPartFile($br5); $d = [SwTools]::OpenEditable($br5)
  $log += [SwBuild]::PolyExtrudeM($d, (mm @(-10, -22.5, 10, -22.5, 10, 22.5, -10, 22.5)), $yA / 1000, $yB / 1000, "Small plate (battery)", $true)
  $log += [SwBuild]::RectsTop($d, (mm @(-32, -12, 32, 12)), $tTop / 1000, $true, "Long plate (chassis)")
  $log += [SwBuild]::RectsTop($d, (mm @(-10, $Z1, 10, $Z2,  -10, (-$Z2), 10, (-$Z1))), ($tTop + $STRUT) / 1000, $true, "Struts")
  $log += "after struts: " + [SwBuild]::Report($d)
  $tri = New-Object 'System.Collections.Generic.List[double[]]'
  foreach ($s in 1, -1) {
    $tri.Add([double[]](mm @(($s * $Z1), -3,  ($s * ($Z1 - 4)), -3,  ($s * $Z1), -7)))            # top inner 4 mm
    $tri.Add([double[]](mm @(($s * $Z2), -3,  ($s * ($Z2 + 2)), -3,  ($s * $Z2), -5)))            # top outer 2 mm
    $tri.Add([double[]](mm @(($s * $Z1), $yA, ($s * ($Z1 - 4)), $yA, ($s * $Z1), ($yA + 4))))     # bottom inner 4 mm
    $tri.Add([double[]](mm @(($s * $Z2), $yA, ($s * ($Z2 + 4)), $yA, ($s * $Z2), ($yA + 4))))     # bottom outer 4 mm
  }
  $vBefore = [SwBuild]::Report($d)
  $log += [SwBuild]::PolysRightMid($d, $tri, 0.020, -0.0145, 0.0145, "Gussets")
  $vAfter = [SwBuild]::Report($d)
  $log += "after gussets: $vAfter"
  $v0 = [double]([regex]::Match($vBefore, 'volume ([\d.]+)').Groups[1].Value); $v1 = [double]([regex]::Match($vAfter, 'volume ([\d.]+)').Groups[1].Value)
  $boxSame = ([regex]::Match($vBefore, 'box .*').Value) -eq ([regex]::Match($vAfter, 'box .*').Value)
  $log += "gusset check: volume +$('{0:F2}' -f ($v1 - $v0)) cm3 (expected +1.04), bounding box unchanged: $boxSame"
  if ([Math]::Abs(($v1 - $v0) - 1.04) -gt 0.08 -or -not $boxSame) { throw "gussets not where intended - stopping" }
  $log += [SwBuild]::HolesThrough($d, (mm @(20, 0, 3.4,  -20, 0, 3.4)), "Chassis M3 holes")
  $log += [SwBuild]::HolesThrough($d, (mm @(0, 18, 3.4,  0, -18, 3.4)), "Battery M3 holes")
  $log += [SwBuild]::SetAbs($d)
  $log += "BRACKET v5: " + [SwBuild]::ComOf($d) + " | " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "drop_bracket_v5")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "drop_bracket_v5.stl"))
  [SwTools]::CloseAll()

  Copy-Item $asmE $asmF -Force
  $a = [SwTools]::OpenEditable($asmF)
  $log += [SwBuild]::Replace($a, "battery drop bracket v4-1", $br5)
  # the holder and its 2 screws + nuts are placed (not mated) in rev E: move them up the 40 mm the struts lost
  $log += [SwBuild]::Place($a, "kit 18650 holder screw mount v3-1", [double[]]@(0,0,1,0,1,0,-1,0,0), 0.687858937631033, 0.850472489819894, 1.30322953952163)
  foreach ($m in @(@('M3 hex nut-13',853.472489819894,1321.22953952163), @('M3 hex nut-14',853.472489819894,1285.22953952163), @('M3x10 flat head screw-6',848.972489819894,1321.22953952163), @('M3x10 flat head screw-7',848.972489819894,1285.22953952163))) {
    $log += [SwBuild]::Move($a, $m[0], 0.687858937631033, $m[1] / 1000, $m[2] / 1000)
  }
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwBuild]::Save($a)
  [SwTools]::CloseAll()
  $log += [SwTools]::ExportStlFine($br5, (Join-Path $root "STL for printing\battery drop bracket v5 70mm (print 1).stl"))
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "build_revF_log.txt")
