# build_chassis_revC_light.ps1 - lightened copy of "arduino chassis revC battery screw" (rev C is kept).
# Left untouched (the motor mounts and what they need):
#   - both SIDE walls (X +-41..46): hip-servo windows (Y 22..34.5), servo ear-screw holes, thickened upper walls;
#   - the 4 board standoffs (|X| 33.6..41, |Z| 18.6..26, 6 mm tall) and their M2.5 holes;
#   - the battery screw / bracket boss at the floor centre and the bottom face of the floor (stays CLOSED).
# Removed:
#   - FRONT/BACK walls (Z +-26..31): two windows each, X 10..33 and -33..-10, Y 8..36, 3 mm corner radius.
#     Kept: 5 mm corner posts to the side walls, 6 mm top rim, 8 mm above the floor, and a 20 mm centre pillar
#     carrying the two 3.3 mm holes at X +-5, Y 19.15.
#   - FLOOR: 2.5 mm deep pockets from the inside in the 4 quadrants (X 7..38, Z 7..23, minus the standoff corners),
#     leaving a full-thickness cross of 14 mm ribs through the centre and 3 mm margins to the walls.
# Chassis local (mm): X lateral, Y up (floor -5..0, Top Plane = floor top), Z fore-aft.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$team = "C:\Users\drago\Documents\capstone 3d printed parts"
$src = Join-Path $np "arduino chassis revC battery screw.SLDPRT"
$ch = Join-Path $np "arduino chassis revC light.SLDPRT"
$asmSrc = Join-Path $np "walker assy revC battery screw.SLDASM"
$asm = Join-Path $np "walker assy revC light.SLDASM"
function mm([double[]]$v) { ,($v | ForEach-Object { $_ / 1000.0 }) }
# rounded rectangle as a polygon (corner radius r, 6 segments per corner), coordinates in mm
function rrect([double]$xa, [double]$ya, [double]$xb, [double]$yb, [double]$r) {
  $pts = New-Object System.Collections.Generic.List[double]
  $cx = @(($xb - $r), ($xa + $r), ($xa + $r), ($xb - $r)); $cy = @(($yb - $r), ($yb - $r), ($ya + $r), ($ya + $r))   # (the comma binds tighter than + and -)
  for ($k = 0; $k -lt 4; $k++) { for ($i = 0; $i -le 6; $i++) { $a = (90 * $k + 15 * $i) * [Math]::PI / 180
    $pts.Add($cx[$k] + $r * [Math]::Cos($a)); $pts.Add($cy[$k] + $r * [Math]::Sin($a)) } }
  ,$pts.ToArray()
}
$teamBefore = (Get-ChildItem $team -Recurse -File | Measure-Object LastWriteTime -Maximum).Maximum
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  Copy-Item $src $ch -Force
  $d = [SwTools]::OpenEditable($ch)
  $log += "before: " + [SwBuild]::Report($d)
  # front/back wall windows (through all along Z: only the two end walls are in their path)
  $log += [SwBuild]::PolyCutFrontThrough($d, (mm (rrect 10 8 33 36 3)), "Wall window +X")
  $log += [SwBuild]::PolyCutFrontThrough($d, (mm (rrect -33 8 -10 36 3)), "Wall window -X")
  $log += "after windows: " + [SwBuild]::Report($d)
  # floor pockets, 2.5 mm deep from the floor top, one L-shaped outline per quadrant (Top Plane sketch coords)
  foreach ($sx in 1, -1) { foreach ($sz in 1, -1) {
    $L = @(7, 7,  38, 7,  38, 17.6,  32.6, 17.6,  32.6, 23,  7, 23)
    $p = @(); for ($i = 0; $i -lt $L.Count; $i += 2) { $p += $sx * $L[$i]; $p += $sz * $L[$i + 1] }
    $log += [SwBuild]::PolyCutY($d, (mm $p), -0.0025, 0.001, "Floor pocket $sx $sz")
  } }
  $log += [SwBuild]::SetAbs($d)
  $log += "CHASSIS revC light: " + [SwBuild]::ComOf($d) + " | " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "chassis_revC_light")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "chassis_revC_light.stl"))
  [SwBuild]::Close($d)

  Copy-Item $asmSrc $asm -Force
  $a = [SwTools]::OpenEditable($asm)
  $log += [SwBuild]::Replace($a, "arduino chassis revC battery screw-1", $ch)
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwBuild]::SaveAs($a, $asm)
  [SwTools]::CloseAll()
  $log += [SwTools]::ExportStlFine($ch, (Join-Path $root "STL for printing\arduino chassis revC light (print 1).stl"))
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$teamAfter = (Get-ChildItem $team -Recurse -File | Measure-Object LastWriteTime -Maximum).Maximum
$log += "team folder newest file: before $teamBefore, after $teamAfter"
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "build_chassis_revC_light_log.txt")
