# build_108B.ps1 - hip support outer leg rev B (2026-11-28).
# Why: on the robot the thigh sits on its horn 2 mm further OUT from the midline than in the CAD model (user, from the
# fitted parts). With 108-A the journal ring's inner face (x 62.3) would then stand 1.7 mm inside the thigh's pivot
# flange (x 62..64 instead of 60..62). Only 108 changes (user): 106-A, 107-A and 104-D stay as printed.
#   108-B = 108-A with everything that belongs to the thigh moved 2 mm out:
#     outside face x 74 -> 76, journal ring x 62.3..74 -> 64.3..76 (still 11.7 mm long, bore 12.3),
#     leg plate x 69..74 -> 71..76, tongue 2 mm longer (x 46..76).
#     The two M2 screw holes stay over the arch's pilot holes (x 53.5 and 59 from the midline).
# Hip coordinates (mm): x out from the robot's midline, y up from the hip axis, z forward.
# Part frame as 108-A: X = y (up), Y = x - xOut (0 = its outside face, the part is on -Y), Z = -z.
# The cut / hole helpers are the ones of build_hip_support.ps1 (class HS), read from that file so there is one copy.
# The script works in a SolidWorks that is already open without hiding it or closing its documents; it starts its own
# hidden one (and quits it) only when none is running.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$hs = [regex]::Match((Get-Content "$PSScriptRoot\build_hip_support.ps1" -Raw), '(?s)\$hs = @"\r?\n(.*?)\r?\n"@').Groups[1].Value
if (-not $hs) { throw "class HS not found in build_hip_support.ps1" }
$att = @"
public static class Att {
  // use the running SolidWorks as it is (true), or start a hidden one (false)
  public static bool Attach() {
    try { SwTools.App = (SldWorks)Marshal.GetActiveObject("SldWorks.Application"); return true; }
    catch { SwTools.Connect(false); return false; }
  }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '') + "`n" + $hs + "`n" + $att) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$stlDir = Join-Path $root "STL for printing"
function mm([double[]]$v) { ,[double[]]($v | ForEach-Object { $_ / 1000.0 }) }
function rect([double]$y0, [double]$y1, [double]$z0, [double]$z1, [int]$zs) { mm @($y0, ($zs * $z0), $y1, ($zs * $z0), $y1, ($zs * $z1), $y0, ($zs * $z1)) }
function engrave($d, [double[]]$face, [double[]]$dir, [string]$text, [double]$h, [string]$name) {
  $r = [SwBuild]::EngraveText($d, $face, $dir, $text, $h / 1000.0, 0.0006, $name)
  $m = [regex]::Match($r, 'sketch x axis = model \(([-\d.]+), ([-\d.]+), ([-\d.]+)\)')
  if ($m.Success) { $ax = [double[]]@([double]$m.Groups[1].Value, [double]$m.Groups[2].Value, [double]$m.Groups[3].Value)
    $r = $r + " | retry: " + [SwBuild]::EngraveText($d, $face, $ax, $text, $h / 1000.0, 0.0006, $name) }
  $r
}
$log = @("build_108B $(Get-Date -Format s)")

# ---------------- dimensions (hip coordinates, mm). Unchanged from 108-A unless marked.
$thighOut = 2.0                                                      # NEW: the thigh sits this much further out than the model
$xWall = 46.0; $archTop = 27.5; $tongT = 3.0; $legT = 5.0; $legY0 = 8.0
$jointX = @(53.5, 59.0); $clearD = 2.4                               # over the arch's pilot holes (106-A / 107-A)
$xOut = 74.0 + $thighOut                                             # 76: outside face = the end of the thigh's journal
$ringR = 9.5; $ringX0 = 62.3 + $thighOut; $boreD = 12.3              # 64.3: 0.3 mm from the thigh's flange (x 62..64)
$halfW = [Math]::Round($ringR * [Math]::Sqrt(2), 2)                  # 13.44: the ring's 45 deg point ends on the print face

$file = "108-B hip support outer leg"; $path = Join-Path $np "$file.SLDPRT"
if (Test-Path $path) { Remove-Item $path -Force }                    # this script's own output
$own = -not [Att]::Attach(); $log += $(if ($own) { "started a hidden SolidWorks" } else { "working in the SolidWorks that is open (nothing hidden or closed)" })
try {
  $log += [SwBuild]::NewPartFile($path); $d = [SwTools]::OpenEditable($path)
  $log += [SwBuild]::PolyExtrudeM($d, (rect $archTop ($archTop + $tongT) (-$halfW) $halfW 1), 0.0, -($xOut - $xWall) / 1000, "Tongue", $true)
  $log += [SwBuild]::PolyExtrudeM($d, (rect $legY0 ($archTop + $tongT) (-$halfW) $halfW 1), 0.0, -$legT / 1000, "Leg plate", $true)
  $tear = New-Object System.Collections.Generic.List[double]
  $tear.Add(0.0); $tear.Add($ringR * [Math]::Sqrt(2) / 1000)             # the point, toward z + (the print face)
  for ($a = 45; $a -le 315; $a += 5) { $t = $a * [Math]::PI / 180; $tear.Add($ringR * [Math]::Sin($t) / 1000); $tear.Add($ringR * [Math]::Cos($t) / 1000) }
  $log += [SwBuild]::PolyExtrudeM($d, $tear.ToArray(), 0.0, -($xOut - $ringX0) / 1000, "Journal ring", $true)
  $log += [HS]::HoleY($d, 0.0, 0.0, $boreD / 1000, "Journal bore")
  foreach ($x in $jointX) { $log += [HS]::HoleX($d, ($x - $xOut) / 1000, 0.0, $clearD / 1000, 0.035, 1, "Screw hole M2 x$x") }
  $log += engrave $d ([double[]]@(0.019, 0.0, 0.0)) ([double[]]@(0, 0, 1)) "108 B" 4.0 "Part number 108-B"
  if ($log | Where-Object { $_ -match 'FAILED' }) { throw "a feature failed" }
  $log += [SwBuild]::SetAbs($d)
  $rep = [SwBuild]::Report($d)
  # expected: 108-A (6.94 cm3) + 2 mm more tongue (3 x 26.88 x 2 = 0.16 cm3); box y -30 (tongue, from the wall to the outside face)
  $log += "108-B: $rep | expected volume about 7.10 cm3, box x[-9.5,30.5] y[-30.0,0.0..0.2] z[-13.4,13.4]"
  if ($rep -notmatch 'y\[-30\.0,') { throw "108-B has the wrong length: $rep" }
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "hip_support_108-B")
  [SwBuild]::Close($d)
  $log += [SwTools]::ExportStlFine($path, (Join-Path $stlDir "$file (print 2).STL"))
} catch { $log += "ERROR: $_ $($_.ScriptStackTrace)" }
finally { if ($own) { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() } }
$log | Out-File (Join-Path $PSScriptRoot "build_108B_log.txt") -Encoding utf8
$log
