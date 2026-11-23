# build_revH.ps1 - chassis rev H (2026-11-20): rev G (7 mm drop) with the USB access hole moved to the +X side wall
# (L leg side). On the real robot the Nano's micro-USB faces +X; the CAD Nano faces -X. Only the USB hole moves
# (user: the XT30 floor opening stays where it is). The +X side mirrors the -X side: L hip servo (ServoMotor 2-6)
# underside flat at Y 22.0 over X 26..58, left thigh at X +60.
# Input:  new_parts/arduino chassis revG usb.SLDPRT (build_revG.ps1 output, unlabelled)
# Output: new_parts/arduino chassis revH usb.SLDPRT (unlabelled; label_revG.ps1 makes 101-H and puts it in the assembly)
param([double]$DROP = 7.0)
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$src = Join-Path $np "arduino chassis revG usb.SLDPRT"
$dst = Join-Path $np "arduino chassis revH usb.SLDPRT"
function vol([string]$rep) { [double]([regex]::Match($rep, 'volume ([\d.]+)').Groups[1].Value) }
$UAX = 22.35 - $DROP; $UZ = 6.25; $UY0 = $UAX - 4.75; $UY1 = $UAX + 4.75; $UR = 2.0
$expU = -((2 * $UZ) * ($UY1 - $UY0) - (4 - [Math]::PI) * $UR * $UR) * 5 / 1000
$log = @("rev H $(Get-Date -Format s): USB hole -X -> +X, Y $UY0..$UY1, Z +-$UZ")
[SwTools]::Connect($false) | Out-Null
try {
  Copy-Item $src $dst -Force
  $d = [SwTools]::OpenEditable($dst)
  $v0 = [SwBuild]::Report($d); $log += "rev G: $v0"
  # remove the -X hole
  $r0 = [SwBuild]::DeleteFeature($d, "USB access hole"); $log += $r0
  if ($r0 -notmatch 'deleted True') { throw $r0 }
  $v1 = [SwBuild]::Report($d); $dv = (vol $v1) - (vol $v0)
  $log += "after removing the -X hole: $v1 (volume +$('{0:F3}' -f $dv), expected +$('{0:F3}' -f (-$expU)))"
  if ([Math]::Abs($dv + $expU) -gt 0.05) { throw "removing the -X hole changed the volume by $dv - stopping" }
  # same rounded-rectangle profile, cut toward +X
  $pts = New-Object System.Collections.Generic.List[double]
  $cz = @(($UZ - $UR), (-$UZ + $UR), (-$UZ + $UR), ($UZ - $UR)); $cy = @(($UY1 - $UR), ($UY1 - $UR), ($UY0 + $UR), ($UY0 + $UR))
  for ($k = 0; $k -lt 4; $k++) { for ($i = 0; $i -le 6; $i++) { $ang = (90 * $k + 15 * $i) * [Math]::PI / 180
    $pts.Add(($cz[$k] + $UR * [Math]::Cos($ang)) / 1000); $pts.Add(($cy[$k] + $UR * [Math]::Sin($ang)) / 1000) } }
  $r = [SwBuild]::PolyCutRightBlind($d, $pts.ToArray(), 0.050, 1, "USB access hole +X"); $log += $r
  if ($r -notmatch ': ok') { throw "+X cut failed: $r" }
  $v2 = [SwBuild]::Report($d); $dv2 = (vol $v2) - (vol $v1)
  $log += "+X hole: volume $('{0:F3}' -f $dv2) cm3 (expected $('{0:F3}' -f $expU))"
  if ([Math]::Abs($dv2 - $expU) -gt 0.05) { throw "+X hole removed $dv2 cm3 - stopping before save" }
  $log += [SwBuild]::SetAbs($d)
  $log += "CHASSIS revH: " + [SwBuild]::ComOf($d) + " | " + $v2
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "chassis_revH")
} catch { $log += "ERROR: $_" } finally { try { [SwTools]::CloseAll() } catch {} }
$log | Out-File (Join-Path $PSScriptRoot "build_revH_log.txt") -Encoding utf8
$log
