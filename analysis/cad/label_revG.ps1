# label_revG.ps1 - part-number labels (rule 2026-11-20: every part and STL gets a number + rev, engraved so it reads
# on the printed part). Register: analysis/cad/PART_REGISTER.md.
#  - 101-H chassis (2026-11-20, USB hole on the +X wall; build_revH.ps1) replaces 101-G in the assembly; same label place.
#    Run -Only 101-H; 101-G stays as the superseded rev.
#  - 101-G chassis: "101 G" on the +Z outer wall face, centred X 0, Y -5 mm (below the wall window, above the floor bottom).
#  - 102-F battery drop bracket (v6 = 6th version = F): "102 F" (4 mm) on the long plate's underside, centred X +21,
#    Z +6.5 mm (reads along X, beside the M3 socket head at X 20, Z 0; outboard of the struts at |X| <= 10).
# Face-sketch text can only run along the face sketch's x axis (EngraveText reports the axis if not).
# The assembly already points at the numbered files (first run 2026-11-20); rerunning rebuilds them in place.
# Works on numbered COPIES of the build_revG.ps1 outputs; swaps them into walker assy revG and exports numbered STLs.
#  - 103-C 18650 holder (v3): "103 C" 3.5 mm on the +X end wall, only 0.4 deep (the walls are 1.5 mm).
#  - 104-B thigh linkage (A = team original): "104 B" 4.5 mm on the top face (Y 5), full-width part between the horn
#    pocket's screw hole (Z 19..20) and the neck cut-outs (Z 31), centred X 0, Z 25.5, reading across the link (the face only takes text along X).
#  - 105-B shin and foot (A = team original): "105 B" 5 mm on the foot's top face (Y 15; lens-shaped, widest at Z 5..10), centred X 0, Z 7.5.
#  -Only: part numbers to (re)label, e.g. -Only 103,104. Parts used twice (thighs, shins) are replaced in every instance.
param([double]$Depth = 0.6, [string[]]$Only = @())
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$stlDir = Join-Path $root "STL for printing"
$parts = @(
  @{ src = "arduino chassis revG usb"; num = "101-G"; text = "101 G"; face = @(0, -5, 31); dir = @(1, 0, 0); h = 6.0; comp = "101-G arduino chassis revG usb-1" },
  @{ src = "arduino chassis revH usb"; num = "101-H"; text = "101 H"; face = @(0, -5, 31); dir = @(1, 0, 0); h = 6.0; comp = "101-G arduino chassis revG usb-1" },
  @{ src = "battery drop bracket v6 70mm"; num = "102-F"; text = "102 F"; face = @(21, -3, 6.5); dir = @(1, 0, 0); h = 4.0; comp = "102-F battery drop bracket v6 70mm-1" },
  @{ src = "kit 18650 holder screw mount v3"; num = "103-C"; text = "103 C"; face = @(34, -7.5, 0); dir = @(0, 0, 1); h = 3.5; depth = 0.4; comp = "103-C kit 18650 holder screw mount v3-1"; stl = "print 1" },
  @{ src = "thigh linkage opt"; num = "104-B"; text = "104 B"; face = @(0, 5, 25.5); dir = @(1, 0, 0); h = 4.5; comp = "104-B thigh linkage opt-1"; stl = "print 2" },
  @{ src = "shin and foot ch5 opt fillets"; num = "105-B"; text = "105 B"; face = @(0, 15, 7.5); dir = @(1, 0, 0); h = 5.0; comp = "105-B shin and foot ch5 opt fillets-1"; stl = "print 2" }
)
if ($Only.Count) { $parts = @($parts | Where-Object { $Only -contains $_.num -or $Only -contains $_.num.Split('-')[0] }) }
$log = @("label_revG $(Get-Date -Format s)")
[SwTools]::Connect($false) | Out-Null
try {
  foreach ($p in $parts) {
    $src = Join-Path $np "$($p.src).SLDPRT"; $dst = Join-Path $np "$($p.num) $($p.src).SLDPRT"
    Copy-Item $src $dst -Force
    $d = [SwTools]::OpenEditable($dst)
    $log += "$($p.num) before: " + [SwBuild]::Report($d)
    $dep = $Depth; if ($p.depth) { $dep = $p.depth }
    $fp = [double[]]($p.face | ForEach-Object { $_ / 1000.0 })
    $r = [SwBuild]::EngraveText($d, $fp, [double[]]$p.dir, $p.text, $p.h / 1000.0, $dep / 1000.0, "Part number $($p.num)")
    $m = [regex]::Match($r, 'sketch x axis = model \(([-\d.]+), ([-\d.]+), ([-\d.]+)\)')
    if ($m.Success) {   # this face's text axis differs from the requested one: use the face's own axis
      $log += $r
      $ax = [double[]]@([double]$m.Groups[1].Value, [double]$m.Groups[2].Value, [double]$m.Groups[3].Value)
      $r = [SwBuild]::EngraveText($d, $fp, $ax, $p.text, $p.h / 1000.0, $dep / 1000.0, "Part number $($p.num)")
    }
    $log += $r
    if ($r -notmatch ': ok') { throw "label failed on $($p.num): $r" }
    $log += "$($p.num) after: " + [SwBuild]::Report($d)
    $log += [SwBuild]::Save($d)
    $log += [SwTools]::ExportViews($d, $np, "label_$($p.num)")
    [SwTools]::CloseAll()
    $p.path = $dst
  }
  $asm = Join-Path $np "walker assy revG.SLDASM"
  $a = [SwTools]::OpenEditable($asm)
  foreach ($p in $parts) { $log += [SwBuild]::Replace($a, $p.comp, $p.path) }
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Save($a)
  [SwTools]::CloseAll()
  foreach ($p in $parts) { $q = "print 1"; if ($p.stl) { $q = $p.stl }; $log += [SwTools]::ExportStlFine($p.path, (Join-Path $stlDir "$($p.num) $($p.src) ($q).stl")) }
} catch { $log += "ERROR: $_" } finally { try { [SwTools]::CloseAll() } catch {} }
$log | Out-File (Join-Path $PSScriptRoot "label_revG_log.txt") -Encoding utf8
$log
