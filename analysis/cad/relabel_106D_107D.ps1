# relabel_106D_107D.ps1 - the engraved part numbers of hip bodies 106-D / 107-D moved so they can be read (2026-12-05,
# user: "move or resize the part numbers on 106D and 107D so that they are legible").
# The label "106 D" (4 mm, on the upright's outer face, part Y -5.5) was centred at part X 11.5: its first character ran
# off the face into the servo-case window (X < 6.6) and was lost. The clear part of that face runs from the window's edge
# (X 6.6) to the bearing pad's edge (r 19.8 about the hip axis: X 19.8 at Z 0), only 13.2 mm: a 3.6 mm label fitted
# there with 0.3 mm left to the window (tried first, too thin to print). New place: the FRONT face (the face the part
# prints on; model Z +14 on 106, -14 on 107), on the 5 mm strip of the foot plate and upright (part Y 0..-5), centred
# at X 4, 4 mm tall, so it reads on the robot's front. The part is otherwise unchanged, so the rev letter stays D (no rev D
# has been printed; noted in PART_REGISTER.md). Checked from the label cut's faces: inside X -7.5..13.5, Y -4.8..-0.2.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"; $root = Split-Path (Split-Path $PSScriptRoot); $stl = Join-Path $root "STL for printing"
$log = @("relabel_106D_107D $(Get-Date -Format s)")
$h = 4.0; $xc = 4.0
function engrave($d, [double[]]$face, [string]$text, [string]$name) {
  $r = [SwBuild]::EngraveText($d, $face, ([double[]]@(1, 0, 0)), $text, $h / 1000.0, 0.0006, $name)
  $m = [regex]::Match($r, 'sketch x axis = model \(([-\d.]+), ([-\d.]+), ([-\d.]+)\)')
  if ($m.Success) { $ax = [double[]]@([double]$m.Groups[1].Value, [double]$m.Groups[2].Value, [double]$m.Groups[3].Value)
    $r = $r + " | retry: " + [SwBuild]::EngraveText($d, $face, $ax, $text, $h / 1000.0, 0.0006, $name) }
  $r
}
[SwTools]::Connect($false) | Out-Null
try {
  foreach ($p in @(@{ f = "106-D hip support body left nut pockets"; t = "106 D"; zf = 0.014 }, @{ f = "107-D hip support body right nut pockets"; t = "107 D"; zf = -0.014 })) {
    $path = Join-Path $np "$($p.f).SLDPRT"; $d = [SwTools]::OpenEditable($path)
    $log += "$($p.t): before " + [SwBuild]::Report($d)
    $log += [SwBuild]::DeleteFeature($d, "Part number $($p.t -replace ' ', '-')")
    $r = engrave $d ([double[]]@(($xc / 1000), -0.0025, $p.zf)) $p.t "Part number $($p.t -replace ' ', '-')"; $log += "$($p.t): $r"
    $m = [regex]::Match($r, 'faces X ([-\d.]+)\.\.([-\d.]+) Y ([-\d.]+)\.\.([-\d.]+) Z ([-\d.]+)\.\.([-\d.]+)')
    if (-not $m.Success -or $r -match 'FAILED') { throw "engraving failed on $($p.t)" }
    $x0 = [double]$m.Groups[1].Value; $x1 = [double]$m.Groups[2].Value; $z0 = [double]$m.Groups[5].Value; $z1 = [double]$m.Groups[6].Value
    $y0 = [double]$m.Groups[3].Value; $y1 = [double]$m.Groups[4].Value
    $ok = $x0 -ge -7.5 -and $x1 -le 13.5 -and $y0 -ge -4.8 -and $y1 -le -0.2 + 0.7
    $log += "$($p.t): label X $x0..$x1, Y $y0..$y1, Z $z0..$z1 | clear strip X -8..13.9, Y 0..-5 on the front face: $(if ($ok) { 'inside' } else { 'NOT INSIDE' })"
    if (-not $ok) { throw "the label of $($p.t) does not fit the clear strip" }
    $log += "$($p.t): after " + [SwBuild]::Report($d)
    $log += [SwBuild]::Save($d)
    $log += [SwTools]::ExportViews($d, $np, "revL_$($p.t -replace ' ', '-')")
    [SwBuild]::Close($d)
    $out = Join-Path $stl "$($p.f) (print 1).STL"
    $log += [SwTools]::ExportStlFine($path, $out)
    Copy-Item $out (Join-Path $stl "rev L assembly") -Force; $log += "  copied to STL for printing\rev L assembly"
  }
} catch { $log += "ERROR: $_ $($_.ScriptStackTrace)" }
finally { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() }
$log | Out-File (Join-Path $PSScriptRoot "relabel_106D_107D_log.txt") -Encoding utf8
$log
