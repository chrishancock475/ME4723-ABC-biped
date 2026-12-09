# build_straightness_gauge.ps1 - 114-A leg straightness gauge (2026-12-05).
# Why (user): "design a printed part that is straight and will validate the straightness of the joints on either side of
# the robot via visual inspection"; hip pivot hole open, knee not; check knee and hip; pointer and scale; Bambu Lab H2S.
# The right knee zero drifted 2 deg in a day and that alone made the walk fall; standing readings do not show it.
# How it works: a flat plate lies against the OUTSIDE of one leg. A pin goes into the thigh's open hip pivot bore and a
# fork straddles the thigh's 14 mm neck, so the gauge takes the thigh's line. Two pairs of blocks then stand next to
#   - the chassis side wall's front and rear edges (hip reader, 31 mm from the hip axis), and
#   - the shin's 14 mm neck (knee reader, 46 mm below the knee axis),
# each with a wall that is SLANTED to the edge it reads. Looking through the plate's window, the edge disappears under the
# wall at one place; a groove in the wall there gives the angle (long groove = 0 = straight, one groove per degree, +-3).
# The part is symmetric about its centre line, so the same gauge fits the left and the right leg.
# Hip coordinates (mm): x out from the midline, y up from the hip axis, z forward. u = -y (down the leg), v = z.
# Part frame: X = u, Z = +-v (symmetric), Y = 79 - x: the plate is Y -4..0 (its robot-side face at x 79, 3 mm outside the
# end of the thigh's journal on the robot, x 76), everything else stands on it toward the robot (+Y). Print: plate down.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$att = @"
public static class Att {
  public static bool Attach() {
    try { SwTools.App = (SldWorks)Marshal.GetActiveObject("SldWorks.Application"); return true; }
    catch { SwTools.Connect(false); return false; }
  }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '') + "`n" + $att) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$stlDir = Join-Path $root "STL for printing"
function mm([double[]]$v) { ,[double[]]($v | ForEach-Object { $_ / 1000.0 }) }
function mir([double[]]$p) { $o = [double[]]$p.Clone(); for ($i = 1; $i -lt $o.Length; $i += 2) { $o[$i] = -$o[$i] }; ,$o }
function circ([double]$r) { $l = @(); for ($a = 0; $a -lt 360; $a += 5) { $t = $a * [Math]::PI / 180; $l += $r * [Math]::Cos($t); $l += $r * [Math]::Sin($t) }; ,[double[]]$l }
function engrave($d, [double[]]$face, [double[]]$dir, [string]$text, [double]$h, [string]$name) {
  $r = [SwBuild]::EngraveText($d, $face, $dir, $text, $h / 1000.0, 0.0006, $name)
  $m = [regex]::Match($r, 'sketch x axis = model \(([-\d.]+), ([-\d.]+), ([-\d.]+)\)')
  if ($m.Success) { $ax = [double[]]@([double]$m.Groups[1].Value, [double]$m.Groups[2].Value, [double]$m.Groups[3].Value)
    $r = $r + " | retry: " + [SwBuild]::EngraveText($d, $face, $ax, $text, $h / 1000.0, 0.0006, $name) }
  $r
}
$log = @("build_straightness_gauge $(Get-Date -Format s)")

# ---------------- dimensions (mm)
$xPlate = 79.0; $plateT = 4.0                      # plate's robot-side face; thigh journal ends at x 76 on the robot (74 in CAD)
$headU = @(-14.0, 46.0); $headV = 43.0             # head: over the hip and the chassis edges
$stemU1 = 166.0; $stemV = 23.0                     # stem: down the leg to below the shin's neck
$bossR = 5.5; $bossH = 3.0                         # rests on the end of the journal (x 76)
$pinR = 2.9; $pinH = 13.0                          # 5.8 pin in the 6.0 pivot bore, 10 mm in
$forkU = @(38.0, 60.0); $forkV = @(7.15, 13.15); $forkH = 19.0     # thigh neck 14.0 wide; 0.15 a side; reaches x 60 (thigh x 57..70)
# hip reader: chassis side wall face x 46, front / rear edge 31.0 from the hip axis (model: +31.10 / -30.90)
$hipU = @(14.0, 40.0); $hipV0 = 31.0; $hipU0 = 24.0; $hipK = 0.15; $hipH = 31.5; $hipWin = 22.0   # block ends at x 47.5
# knee reader: shin neck half width 7.0, knee axis at u 100, shin face x 46 (rev L model = the robot)
$kneeU = @(132.0, 160.0); $kneeV0 = 7.0; $kneeU0 = 146.0; $kneeK = 0.25; $kneeH = 31.5; $kneeAx = 100.0  # block ends at x 47.5
$grW = 0.8; $grD = 1.4; $grD0 = 3.0                # grooves: width along u, depth into the wall (0 deg mark deeper)
$degs = -3..3
$hipMarks = $degs | ForEach-Object { $t = [Math]::Tan($_ * [Math]::PI / 180); ($hipK * $hipU0) / ($hipK - $t) }
$kneeMarks = $degs | ForEach-Object { $t = [Math]::Tan($_ * [Math]::PI / 180); ($kneeK * $kneeU0 - $kneeAx * $t) / ($kneeK - $t) }
$log += "hip marks u (deg -3..3): " + (($hipMarks | ForEach-Object { $_.ToString('F2') }) -join ' ')
$log += "knee marks u (deg -3..3): " + (($kneeMarks | ForEach-Object { $_.ToString('F2') }) -join ' ')

# slanted wall u0..u1, v = v0 + (u - uz) k, with a groove at every mark; returns the points u,v from u0 to u1
function wall([double[]]$uu, [double]$v0, [double]$uz, [double]$k, $marks) {
  $p = @($uu[0], ($v0 + ($uu[0] - $uz) * $k))
  for ($i = 0; $i -lt $marks.Count; $i++) {
    $m = $marks[$i]; $dp = $(if ($degs[$i] -eq 0) { $grD0 } else { $grD })
    $a = $m - $grW / 2; $b = $m + $grW / 2; $va = $v0 + ($a - $uz) * $k; $vb = $v0 + ($b - $uz) * $k
    $p += @($a, $va, $a, ($va + $dp), $b, ($vb + $dp), $b, $vb)
  }
  $p += @($uu[1], ($v0 + ($uu[1] - $uz) * $k)); ,[double[]]$p
}
function rev([double[]]$p) { $o = @(); for ($i = $p.Length - 2; $i -ge 0; $i -= 2) { $o += $p[$i]; $o += $p[$i + 1] }; ,[double[]]$o }
$hw = wall $hipU $hipV0 $hipU0 $hipK $hipMarks
$kw = wall $kneeU $kneeV0 $kneeU0 $kneeK $kneeMarks
$hipBlock = [double[]]($hw + @($hipU[1], $headV, $hipU[0], $headV))
$hipWindow = [double[]]($hw + @($hipU[1], $hipWin, $hipU[0], $hipWin))
$kneeBlock = [double[]]($kw + @($kneeU[1], $stemV, $kneeU[0], $stemV))
$kneeWindow = [double[]]($kw + (rev (mir $kw)))
$plate = [double[]]@($headU[0], (-$headV), $headU[1], (-$headV), $headU[1], (-$stemV), $stemU1, (-$stemV), $stemU1, $stemV, $headU[1], $stemV, $headU[1], $headV, $headU[0], $headV)
$fork = [double[]]@($forkU[0], $forkV[0], $forkU[1], $forkV[0], $forkU[1], $forkV[1], $forkU[0], $forkV[1])

$file = "114-A leg straightness gauge"; $path = Join-Path $np "$file.SLDPRT"
if (Test-Path $path) { Remove-Item $path -Force }                    # this script's own output
$own = -not [Att]::Attach(); $log += $(if ($own) { "started a hidden SolidWorks" } else { "working in the SolidWorks that is open (nothing hidden or closed)" })
try {
  $log += [SwBuild]::NewPartFile($path); $d = [SwTools]::OpenEditable($path)
  $T = $plateT / 1000
  $log += [SwBuild]::PolyExtrudeM($d, (mm $plate), 0.0, -$T, "Plate", $true)
  $log += "after plate: " + [SwBuild]::Report($d)
  $log += [SwBuild]::PolyExtrudeM($d, (mm (circ $bossR)), 0.0, $bossH / 1000, "Hip boss", $false)   # own body first: the helper learns the +Y direction from it; the pin then joins it to the plate
  $log += [SwBuild]::PolyExtrudeM($d, (mm (circ $pinR)), 0.0, $pinH / 1000, "Hip pin", $true)
  $log += [SwBuild]::PolyExtrudeM($d, (mm $fork), 0.0, $forkH / 1000, "Thigh fork front", $true)
  $log += [SwBuild]::PolyExtrudeM($d, (mm (mir $fork)), 0.0, $forkH / 1000, "Thigh fork rear", $true)
  $log += [SwBuild]::PolyExtrudeM($d, (mm $hipBlock), 0.0, $hipH / 1000, "Hip reader front", $true)
  $log += [SwBuild]::PolyExtrudeM($d, (mm (mir $hipBlock)), 0.0, $hipH / 1000, "Hip reader rear", $true)
  $log += [SwBuild]::PolyExtrudeM($d, (mm $kneeBlock), 0.0, $kneeH / 1000, "Knee reader front", $true)
  $log += [SwBuild]::PolyExtrudeM($d, (mm (mir $kneeBlock)), 0.0, $kneeH / 1000, "Knee reader rear", $true)
  $r0 = [SwBuild]::Report($d); $log += "before the windows: $r0"
  $log += [SwBuild]::PolyCutY($d, (mm $hipWindow), -$T, 0.001, "Hip window front")
  $log += [SwBuild]::PolyCutY($d, (mm (mir $hipWindow)), -$T, 0.001, "Hip window rear")
  $log += [SwBuild]::PolyCutY($d, (mm $kneeWindow), -$T, 0.001, "Knee window")
  $log += "after the windows: " + [SwBuild]::Report($d)
  $log += engrave $d ([double[]]@(0.095, -$T, 0.0)) ([double[]]@(1, 0, 0)) "114 A" 6.0 "Part number 114-A"
  if ($log | Where-Object { $_ -match 'FAILED' }) { throw "a feature failed" }
  $log += [SwBuild]::SetAbs($d)
  $rep = [SwBuild]::Report($d)
  $log += "114-A: $rep | expected box x[-14,166] y[-4,31.5] z[-43,43]"
  if ($rep -notmatch 'x\[-14\.0,166\.0\] y\[-4\.0,31\.5\] z\[-43\.0,43\.0\]') { throw "114-A has the wrong box: $rep" }
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "straightness_gauge_114-A")
  [SwBuild]::Close($d)
  $log += [SwTools]::ExportStlFine($path, (Join-Path $stlDir "$file (print 1).STL"))
} catch { $log += "ERROR: $_ $($_.ScriptStackTrace)" }
finally { if ($own) { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() } }
$log | Out-File (Join-Path $PSScriptRoot "build_straightness_gauge_log.txt") -Encoding utf8
$log
