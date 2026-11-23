# build_revE.ps1 - assembly revision E: rev D with the strengthened battery drop bracket v4 (bracket_strength.m):
#   - struts moved in to Z +-8..10 so they sit fully on the long plate (v3: Z 10..12 overhung the 22 mm plate's edge);
#   - long plate 64 x 24 mm (was 22 wide);
#   - triangular gussets at both ends of both struts, full 20 mm strut width: top inner 4 mm / outer 2 mm (to the plate
#     edge), bottom inner 4 mm / outer 4 mm (ends at Z +-14, clear of the battery nuts at Z +-18);
#   - 10 x 33 mm window with 4 mm end radii in the middle of each strut (low-stress zone), to win the mass back.
# Unchanged: battery 110 mm below the hip, holes (chassis M3 at X +-20, battery M3 at Z +-18), small plate 20 x 45.
# Frame: Y 0 = long plate top (against the chassis floor), everything below. New files only.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$br3 = Join-Path $np "battery drop bracket v3.SLDPRT"
$br4 = Join-Path $np "battery drop bracket v4.SLDPRT"
$asmD = Join-Path $np "walker assy revD.SLDASM"
$asmE = Join-Path $np "walker assy revE.SLDASM"
function mm([double[]]$v) { ,($v | ForEach-Object { $_ / 1000.0 }) }
function rrect([double]$xa, [double]$ya, [double]$xb, [double]$yb, [double]$r) {
  $pts = New-Object System.Collections.Generic.List[double]
  $cx = @(($xb - $r), ($xa + $r), ($xa + $r), ($xb - $r)); $cy = @(($yb - $r), ($yb - $r), ($ya + $r), ($ya + $r))
  for ($k = 0; $k -lt 4; $k++) { for ($i = 0; $i -le 6; $i++) { $a = (90 * $k + 15 * $i) * [Math]::PI / 180
    $pts.Add($cx[$k] + $r * [Math]::Cos($a)); $pts.Add($cy[$k] + $r * [Math]::Sin($a)) } }
  ,$pts.ToArray()
}
$STRUT = 61.0; $tTop = 3.0; $tBot = 3.0; $Z1 = 8.0; $Z2 = 10.0
$yA = -($tTop + $STRUT); $yB = $yA - $tBot                     # small plate Y -64..-67
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  $d = [SwTools]::OpenReadOnly($br3); $log += "v3: " + [SwBuild]::Report($d); [SwTools]::CloseAll()

  $log += [SwBuild]::NewPartFile($br4); $d = [SwTools]::OpenEditable($br4)
  $log += [SwBuild]::PolyExtrudeM($d, (mm @(-10, -22.5, 10, -22.5, 10, 22.5, -10, 22.5)), $yA / 1000, $yB / 1000, "Small plate (battery)", $true)
  $log += [SwBuild]::RectsTop($d, (mm @(-32, -12, 32, 12)), $tTop / 1000, $true, "Long plate (chassis)")
  $log += [SwBuild]::RectsTop($d, (mm @(-10, $Z1, 10, $Z2,  -10, (-$Z2), 10, (-$Z1))), ($tTop + $STRUT) / 1000, $true, "Struts")
  $log += "after struts: " + [SwBuild]::Report($d)
  # gussets: triangles in the Z-Y plane, extruded across the 20 mm strut width (X -10..10)
  $tri = New-Object 'System.Collections.Generic.List[double[]]'
  foreach ($s in 1, -1) {
    $tri.Add([double[]](mm @(($s * $Z1), -3,  ($s * ($Z1 - 4)), -3,  ($s * $Z1), -7)))            # top inner 4 mm
    $tri.Add([double[]](mm @(($s * $Z2), -3,  ($s * ($Z2 + 2)), -3,  ($s * $Z2), -5)))            # top outer 2 mm (to the plate edge)
    $tri.Add([double[]](mm @(($s * $Z1), $yA, ($s * ($Z1 - 4)), $yA, ($s * $Z1), ($yA + 4))))     # bottom inner 4 mm
    $tri.Add([double[]](mm @(($s * $Z2), $yA, ($s * ($Z2 + 4)), $yA, ($s * $Z2), ($yA + 4))))     # bottom outer 4 mm (to Z 14)
  }
  $vBefore = [SwBuild]::Report($d)
  $log += [SwBuild]::PolysRightMid($d, $tri, 0.020, -0.0145, 0.0145, "Gussets")
  $vAfter = [SwBuild]::Report($d)
  $log += "after gussets: $vAfter"
  $v0 = [double]([regex]::Match($vBefore, 'volume ([\d.]+)').Groups[1].Value); $v1 = [double]([regex]::Match($vAfter, 'volume ([\d.]+)').Groups[1].Value)
  $boxSame = ([regex]::Match($vBefore, 'box .*').Value) -eq ([regex]::Match($vAfter, 'box .*').Value)
  $log += "gusset check: volume +$('{0:F2}' -f ($v1 - $v0)) cm3 (expected +1.04), bounding box unchanged: $boxSame"
  if ([Math]::Abs(($v1 - $v0) - 1.04) -gt 0.08 -or -not $boxSame) { throw "gussets not where intended - stopping" }
  # windows through both struts (Front Plane, through all along Z): X -5..5, Y -17..-50, 4 mm end radii
  $log += [SwBuild]::PolyCutFrontThrough($d, (mm (rrect -5 -50 5 -17 4)), "Strut windows")
  $log += [SwBuild]::HolesThrough($d, (mm @(20, 0, 3.4,  -20, 0, 3.4)), "Chassis M3 holes")
  $log += [SwBuild]::HolesThrough($d, (mm @(0, 18, 3.4,  0, -18, 3.4)), "Battery M3 holes")
  $log += [SwBuild]::SetAbs($d)
  $log += "BRACKET v4: " + [SwBuild]::ComOf($d) + " | " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "drop_bracket_v4")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "drop_bracket_v4.stl"))
  [SwTools]::CloseAll()

  Copy-Item $asmD $asmE -Force
  $a = [SwTools]::OpenEditable($asmE)
  $log += [SwBuild]::Replace($a, "battery drop bracket v3-1", $br4)
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwBuild]::Save($a)
  [SwTools]::CloseAll()
  $log += [SwTools]::ExportStlFine($br4, (Join-Path $root "STL for printing\battery drop bracket v4 (print 1).stl"))
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "build_revE_log.txt")
