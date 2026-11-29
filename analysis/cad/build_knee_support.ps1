# build_knee_support.ps1 - outer support for the KNEE (2026-11-28, user: "make supports for the knee joint too with the
# same 2 mm offset from the hips").
# Why: with the hip supports fitted the robot still leans 6.9 deg standing on one foot (7.5 before); the front photo shows a
# kink at the knee. The shin hangs from the knee servo on one side only, as the thigh did from the hip servo.
# How: the knee servo sits on the thigh's INBOARD face exactly as the hip servo sits on the chassis wall (tabs on the face,
# the driven link 9..14 mm from it), turned a quarter turn (its long side runs along the thigh) and facing the midline.
# So the knee support is the hip support (build_hip_support.ps1) turned that way:
#   109-A knee support body LEFT, 110-A knee support body RIGHT (mirror images). Foot plate on the knee servo's two tab
#         screws (now M2 x 12, nuts on the foot plate), upright, and an arch that passes 2.5 mm IN FRONT of the shin's round
#         top (the shin folds backward, so the front stays free). Against the hip bodies the upright and the arch sit
#         higher up the thigh (from 4 mm below the knee axis to 24.5 mm above it; on the hip body they would reach 14 mm
#         below the axis and the shin would hit them when the knee bends more than 8 deg forward).
#         Chirality: the LEFT knee body is the hip's RIGHT-body type (107), the right knee body the 106 type.
#   108-B hip support outer leg is used as it is for the knee's inner leg (2 more per robot): tongue on the front of the
#         arch, 2 x M2 x 8 into the arch's pilot holes, ring on the shin's boss. It already has the 2 mm offset built in.
#   105-D shin = 105-C plus a pivot boss on its inboard face at the knee axis (flange 18 x 2, journal 12 x 14, the 6 mm
#         hole carried through for the horn's centre screw): the same boss as on thigh 104-D.
# Left-knee coordinates (mm): a = inboard from the thigh's inboard face, w = forward (square to the thigh), v = up along
# the thigh from the knee axis.  Body part frame (as the hip bodies): X = w, Y = -a (0 = the thigh's face), Z = -zs * v.
# Print 109 / 110 standing on the end face that points UP the thigh (foot plate, upright and arch all start on it).
# Rev B of the bodies (2026-11-28, the same day): 109-B / 110-B = rev A with a 2 mm chamfer on the arch's lower rear corner.
#   Moved through a simulated walk (analysis/check_support_walk.py) the shin came within 1.4 mm of that corner at the
#   knee's most forward bend (about +12 deg). Rev A was never printed as far as is known; its files are kept.
# Shin rev E (2026-11-28, user: "relieve the shin"): 105-E = 105-D with 2 mm taken off BOTH shoulders over the 14 mm below
#   the knee axis (part x 18.1 instead of 20.1 from z 88 to 98.1, 45 deg run-outs at both ends). The chamfer of body rev B
#   hardly helped: what comes close to the arch at the knee's forward bend is the shin's straight edge just below its round
#   top (gap 1.5 mm at +12 deg, 1.1 at +15). With the relief it is 2.9 / 3.1 mm. Both shoulders, because the same shin is
#   used on both legs turned round. 105-D's file is kept (it may be in an open assembly); its STL goes to superseded.
# -BodiesOnly builds only 109 / 110, -ShinOnly only the shin.
# Works in a SolidWorks that is already open without hiding it or closing its documents (as build_108B.ps1).
param([switch]$BodiesOnly, [switch]$ShinOnly)
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$hs = [regex]::Match((Get-Content "$PSScriptRoot\build_hip_support.ps1" -Raw), '(?s)\$hs = @"\r?\n(.*?)\r?\n"@').Groups[1].Value
if (-not $hs) { throw "class HS not found in build_hip_support.ps1" }
$att = @"
public static class Att {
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
$log = @("build_knee_support $(Get-Date -Format s)")

# ---------------- dimensions. "z" below is the hip script's fore-aft coordinate = MINUS v (down the thigh) at the knee.
$footT = 5.0; $tabPocket = 2.1; $upT = 5.5; $archLen = 16.0          # arch from the thigh's face to 16 mm inboard (as the hip's 46..62)
$footY = @(-8.0, 13.9); $footZ = @(-24.5, 14.0)                      # foot plate: w -8..13.9, v -14..24.5 (as the hip body)
$winY = 6.6; $winZ = @(-17.3, 6.5); $tabZ = @(-22.4, 11.6)          # servo case window; outer ends of the tab pockets
$tabHoleZ = @(9.07, -19.93); $tabHoleD = 2.4                         # v -9.07 and +19.93 (thigh holes at -9.1 / +19.9)
$upY = @(6.6, 27.5); $archY = @(22.5, 27.5)
$colZ = @(-24.5, 4.0)                                                # CHANGED: upright and arch from v -4 up to v +24.5 (hip: z -9.5..14)
$archCh = 2.0                                                        # rev B: chamfer on the arch's corner at (w 22.5, v -4); 1.1 mm of wall left beside the pilot holes
$jointA = @(7.5, 13.0); $pilotD = 1.8                                # pilot holes for 108-B's screws: 7.5 and 13 mm from the face, v 0
$bossD = 12.0; $bossLen = 14.0; $flangeD = 18.0; $flangeT = 2.0      # shin boss (its own frame: knee hub at z 100)

$own = -not [Att]::Attach(); $log += $(if ($own) { "started a hidden SolidWorks" } else { "working in the SolidWorks that is open (nothing hidden or closed)" })
try {
  # ---------------- 109-A / 110-A: knee support bodies (mirror images)
  $bodies = @(@{ num = "109-B"; file = "109-B knee support body left"; text = "109 B"; zs = 1 }, @{ num = "110-B"; file = "110-B knee support body right"; text = "110 B"; zs = -1 })
  if ($ShinOnly) { $bodies = @(); $log += "bodies 109 / 110 left as they are (-ShinOnly)" }
  foreach ($b in $bodies) {
    $path = Join-Path $np "$($b.file).SLDPRT"; $zs = $b.zs; $zm = -$zs      # model Z = zm * z
    if (Test-Path $path) { Remove-Item $path -Force }                     # this script's own output
    $log += [SwBuild]::NewPartFile($path); $d = [SwTools]::OpenEditable($path)
    $log += [SwBuild]::PolyExtrudeM($d, (rect $footY[0] $footY[1] $footZ[0] $footZ[1] $zs), 0.0, -$footT / 1000, "Foot plate", $true)
    $log += [SwBuild]::PolyExtrudeM($d, (rect $upY[0] $upY[1] $colZ[0] $colZ[1] $zs), 0.0, -$upT / 1000, "Upright", $true)
    $archPoly = mm @($archY[0], ($zs * $colZ[0]), $archY[1], ($zs * $colZ[0]), $archY[1], ($zs * $colZ[1]), ($archY[0] + $archCh), ($zs * $colZ[1]), $archY[0], ($zs * ($colZ[1] - $archCh)))
    $log += [SwBuild]::PolyExtrudeM($d, $archPoly, 0.0, -$archLen / 1000, "Arch with chamfered corner", $true)
    $v0 = [HS]::Vol($d)
    $log += [SwBuild]::PolyCutY($d, (rect (-$winY) $winY $tabZ[0] $winZ[0] $zs), -$tabPocket / 1000, 0.001, "Tab pocket rear")
    $log += [SwBuild]::PolyCutY($d, (rect (-$winY) $winY $winZ[1] $tabZ[1] $zs), -$tabPocket / 1000, 0.001, "Tab pocket front")
    $log += [HS]::PolyCutThroughY($d, (rect (-$winY) $winY $winZ[0] $winZ[1] $zs), "Servo case window")
    $v1 = [HS]::Vol($d)
    $expCut = 2 * $winY * (($winZ[1] - $winZ[0]) * $footT + (($winZ[0] - $tabZ[0]) + ($tabZ[1] - $winZ[1])) * $tabPocket)
    $log += "$($b.num): window + tab pockets removed $('{0:F1}' -f ($v0 - $v1)) mm3 (expected $('{0:F1}' -f $expCut))"
    foreach ($z in $tabHoleZ) { $log += [HS]::HoleY($d, 0.0, $zm * $z / 1000, $tabHoleD / 1000, "Tab screw hole M2 z$z") }
    foreach ($a in $jointA) { $log += [HS]::HoleX($d, -$a / 1000, 0.0, $pilotD / 1000, 0.035, 1, "Pilot hole M2 a$a") }
    $zc = ($colZ[0] + $colZ[1]) / 2
    $log += engrave $d ([double[]]@(0.0145, (-$upT / 1000), ($zm * $zc / 1000))) ([double[]]@(0, 0, 1)) $b.text 4.0 "Part number $($b.num)"
    if ($log | Where-Object { $_ -match 'FAILED' }) { throw "a feature failed on $($b.num)" }
    $log += [SwBuild]::SetAbs($d)
    $log += "$($b.num): " + [SwBuild]::Report($d) + " | expected box x[-8.0,27.5] y[-16.0,0.0] z " + $(if ($zm -gt 0) { "[-24.5,14.0]" } else { "[-14.0,24.5]" })
    $log += [SwBuild]::Save($d)
    $log += [SwTools]::ExportViews($d, $np, "knee_support_$($b.num)")
    [SwBuild]::Close($d)
    $log += [SwTools]::ExportStlFine($path, (Join-Path $stlDir "$($b.file) (print 1).STL"))
  }

  if ($BodiesOnly) { throw "bodies only" }
  # ---------------- 105-E: shin with the pivot boss on its inboard face (part Y 0, toward -Y) at the knee hub (x 0, z 100)
  #                  and both shoulders relieved below the knee axis
  $src = Join-Path $np "105-C shin and foot M2 horn.SLDPRT"; $path5 = Join-Path $np "105-E shin and foot knee boss relieved.SLDPRT"
  if (Test-Path $path5) { Remove-Item $path5 -Force }
  Copy-Item $src $path5 -Force
  $d = [SwTools]::OpenEditable($path5)
  $log += "105-E from 105-C: " + [SwBuild]::Report($d)
  $log += [SwBuild]::DeleteFeature($d, "Part number 105-C")
  $log += [HS]::BossY($d, 0.0, 0.100, $flangeD / 2000, $flangeT / 1000, -1, "Pivot flange")
  $log += [HS]::BossY($d, 0.0, 0.100, $bossD / 2000, $bossLen / 1000, -1, "Pivot journal")
  $log += [HS]::HoleY($d, 0.0, 0.100, 0.006, "Horn screw access bore")
  $vB = [HS]::Vol($d)
  # shoulder relief: Top Plane sketch coordinates are (x, -z). Per side: x 18.1 .. 21 between z 88 and 98.1, run-outs to
  # (20.1, 86) below and (20.0, 100) at the knee axis, through the whole part along Y (only the 5 mm plate is there)
  foreach ($sx in 1, -1) {
    $poly = mm @(($sx * 20.0), -100.0, ($sx * 21.0), -100.0, ($sx * 21.0), -86.0, ($sx * 20.1), -86.0, ($sx * 18.1), -88.0, ($sx * 18.1), -98.1)
    $log += [HS]::PolyCutThroughY($d, $poly, "Shoulder relief $(if ($sx -gt 0) { '+x' } else { '-x' })")
  }
  $vR = $vB - [HS]::Vol($d)
  $log += "105-E: the two shoulder reliefs removed $('{0:F1}' -f $vR) mm3 (expected about 240: 2 x 24 mm2 x 5 mm)"
  if ($vR -lt 200 -or $vR -gt 280) { throw "shoulder relief removed $vR mm3, not about 240" }
  $r = [SwBuild]::EngraveText($d, [double[]]@(0.0, 0.015, 0.0075), [double[]]@(1, 0, 0), "105 E", 0.005, 0.0006, "Part number 105-E")
  $m = [regex]::Match($r, 'sketch x axis = model \(([-\d.]+), ([-\d.]+), ([-\d.]+)\)')
  if ($m.Success) { $log += $r; $ax = [double[]]@([double]$m.Groups[1].Value, [double]$m.Groups[2].Value, [double]$m.Groups[3].Value)
    $r = [SwBuild]::EngraveText($d, [double[]]@(0.0, 0.015, 0.0075), $ax, "105 E", 0.005, 0.0006, "Part number 105-E") }
  $log += $r
  if ($log | Where-Object { $_ -match 'FAILED' }) { throw "a feature failed on 105-E" }
  $log += "105-E: " + [SwBuild]::Report($d) + " | expected: 105-C + flange 0.51 + journal 1.36 - bore 0.40 - reliefs 0.24 cm3 = 105-D - 0.24"
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "label_105-E")
  [SwBuild]::Close($d)
  $log += [SwTools]::ExportStlFine($path5, (Join-Path $stlDir "105-E shin and foot knee boss relieved (print 2).STL"))
} catch { if ("$_" -ne "bodies only") { $log += "ERROR: $_ $($_.ScriptStackTrace)" } else { $log += "the shin left as it is (-BodiesOnly)" } }
finally { if ($own) { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() } }
$log | Out-File (Join-Path $PSScriptRoot "build_knee_support_log.txt") -Encoding utf8
$log
