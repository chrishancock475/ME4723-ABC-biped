# build_chassis_revB.ps1 - "arduino chassis revB board inside": a COPY of the team's chassis with windows cut
# through the floor (and the 2 mm hole ledge) so the Nano Motor Carrier's through-hole pin tails clear when the
# board sits on the 4 corner hole pads. Then: swap rev B into the assembly copy, seat the boards, move the
# battery under the floor, check interference, export STLs. The team's chassis file is only read.
# Chassis local coords (mm): X lateral, Y up (floor -5..0, ledge 0..2), Z fore-aft; holes at (+-37.3, +-22.3).
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$src = "C:\Users\drago\Documents\capstone 3d printed parts\arduino chassis.SLDPRT"
$dst = Join-Path $np "arduino chassis revB board inside.SLDPRT"
$trial = Join-Path $np "_chassis_trial.SLDPRT"
$asm = Join-Path $np "walker assy opt ABS.SLDASM"
function mm([double[]]$v) { ,($v | ForEach-Object { $_ / 1000.0 }) }
# window 1: under the two header rows, the Nano sockets and P1/P2  (|X| <= 35, |Z| <= 25.5)
#           (header tails reach |X| 34.8, |Z| 25.0; this notches the corner pads to X 35..41 around the holes at 37.3)
# window 2: under the XT30 battery connector and end header, between the hole pads (|X| <= 40.5, |Z| <= 17.6)
#           (tails reach |X| 39.9, |Z| 17.4; the cavity walls are at |X| 41, |Z| 26)
# (drawn as ONE plus-shaped outline: overlapping rectangles in one sketch are not a valid cut profile)
$rects = mm @(-35, -25.5,  35, -25.5,  35, -17.6,  40.5, -17.6,  40.5, 17.6,  35, 17.6,  35, 25.5,
              -35, 25.5,  -35, 17.6,  -40.5, 17.6,  -40.5, -17.6,  -35, -17.6)
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  # The chassis Top Plane is the TOP of the floor (y = 0): the first depth goes DOWN through the 5 mm floor,
  # the second goes UP through the 2 mm hole-pad ledge (0..2) inside the window (checked on the exported mesh:
  # depths 7.1/0.1 removed only y -5..0.1). It stops far below the hip-servo windows (y 21+).
  $chosen = @(0.0055, 0.0021)
  Copy-Item $src $dst -Force
  $d = [SwTools]::OpenEditable($dst)
  $log += [SwBuild]::PolyCutBoth($d, $rects, $chosen[0], $chosen[1], "Board pin relief")
  $log += [SwBuild]::SetAbs($d)
  $log += "CHASSIS revB: " + [SwBuild]::ComOf($d) + " | " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "chassis_revB")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "chassis_revB.stl"))
  [SwBuild]::Close($d)

  # assembly: swap the chassis, seat the boards on the corner pads, battery under the floor
  $a = [SwTools]::OpenEditable($asm)
  $log += [SwBuild]::Replace($a, "arduino chassis-1", $dst)
  $flip = [double[]]@(1, 0, 0, 0, -1, 0, 0, 0, -1)
  $carrierY = 884.5 + 1.6; $nanoY = $carrierY + 9.0 + 0.3 + 2.5 + 1.6
  $log += [SwBuild]::Place($a, "Arduino Nano Motor Carrier ABX00041-1", $flip, 0.6879, $carrierY / 1000, 1.3032)
  $log += [SwBuild]::Place($a, "Arduino Nano 33 IoT ABX00027-1", $flip, 0.6874, $nanoY / 1000, 1.3032)
  $log += [SwBuild]::Place($a, "kit 18650 in holder (simplified)-1", [double[]]@(1, 0, 0, 0, 1, 0, 0, 0, 1), 0.6879, (877.5 - 0.5 - 19.9) / 1000, 1.3032)
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwTools]::ExportViews($a, $np, "assembly_opt_abs")
  $log += [SwBuild]::SaveAs($a, $asm)
  [SwTools]::CloseAll()
  # print STL (fine) for the new chassis
  $log += [SwTools]::ExportStlFine($dst, (Join-Path $root "STL for printing\arduino chassis revB board inside (print 1).stl"))
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "build_chassis_revB_log.txt")

