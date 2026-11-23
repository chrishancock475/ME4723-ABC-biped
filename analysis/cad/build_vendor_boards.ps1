# build_vendor_boards.ps1 - SolidWorks models of the Arduino Nano Motor Carrier (ABX00041) and Nano 33 IoT
# (ABX00027) built from Arduino's official board files, then placed in "walker assy opt ABS.SLDASM".
# Part frames match the old simplified models: board centre at the origin, component side facing -Y.
# -PartsOnly: rebuild the two board parts and stop (placement is done by place_boards_inside / build_chassis_revB).
param([switch]$PartsOnly)
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
& "$PSScriptRoot\parse_vendor_boards.ps1" | Out-Null
$J = Get-Content "$PSScriptRoot\vendor_boards.json" -Raw | ConvertFrom-Json
$np = Join-Path $PSScriptRoot "new_parts"
$carrierPath = Join-Path $np "Arduino Nano Motor Carrier ABX00041.SLDPRT"
$nanoPath = Join-Path $np "Arduino Nano 33 IoT ABX00027.SLDPRT"
$tPCB = 0.0016
# Altium (x across 50 mm, y along 80 mm) -> carrier sketch coords: sx = y - 40, sy = x - 25  (metres)
function ca([double]$x, [double]$y) { @((($y - 40) / 1000), (($x - 25) / 1000)) }
# Eagle (x along 44 mm, y across 17.78 mm) -> nano sketch coords: sx = x - 22, sy = -(y - 8.89)
function na([double]$x, [double]$y) { @((($x - 22) / 1000), (-($y - 8.89) / 1000)) }
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  # ================= Nano Motor Carrier =================
  $log += [SwBuild]::NewPartFile($carrierPath); $d = [SwTools]::OpenEditable($carrierPath)
  $xy = @(); foreach ($p in $J.carrier.outline) { $xy += ca $p[0] $p[1] }
  $log += [SwBuild]::PolyExtrude($d, [double[]]$xy, 0, $tPCB, "PCB")
  $h = @(); foreach ($p in @(@(2.7, 2.7), @(47.3, 2.7), @(2.7, 77.3), @(47.3, 77.3))) { $h += (ca $p[0] $p[1]) + 0.0026 }
  $log += [SwBuild]::HolesThrough($d, [double[]]$h, "Mounting holes (74.6 x 44.6 pattern)")
  $ok = 0; $fail = 0; $i = 0; $socketH = 0
  foreach ($bd in $J.carrier.bodies) {
    $i++
    $pts = @($bd.pts); if ($pts.Count -gt 3 -and $pts[0][0] -eq $pts[-1][0] -and $pts[0][1] -eq $pts[-1][1]) { $pts = $pts[0..($pts.Count - 2)] }
    if (@($pts | ? { $_[0] -lt -2 -or $_[0] -gt 52 -or $_[1] -lt -2 -or $_[1] -gt 82 -or [double]::IsNaN($_[0]) }).Count -gt 0) { continue }   # corrupt record
    $cxm = (($pts | % { $_[0] }) | Measure -Average).Average; $cym = (($pts | % { $_[1] }) | Measure -Average).Average
    if ([math]::Abs($cxm) -lt 1.5 -and [math]::Abs($cym) -lt 1.5) { continue }   # unplaced bodies parked at the file origin (board corner)
    if ($pts.Count -lt 3 -or ($bd.z1 - $bd.z0) -lt 0.05) { continue }
    $xs = $pts | % { $_[0] }; $ys = $pts | % { $_[1] }
    if ((($xs | Measure -Max).Maximum - ($xs | Measure -Min).Minimum) -lt 0.1 -or (($ys | Measure -Max).Maximum - ($ys | Measure -Min).Minimum) -lt 0.1) { continue }
    # Nano socket height = tallest body over the JDIGITAL1 socket centre (32.6, 39.5)
    if (($xs | Measure -Min).Minimum -le 32.6 -and ($xs | Measure -Max).Maximum -ge 32.6 -and ($ys | Measure -Min).Minimum -le 39.5 -and ($ys | Measure -Max).Maximum -ge 39.5 -and $bd.side -eq 0) { $socketH = [math]::Max($socketH, $bd.z1) }
    $xy = @(); foreach ($p in $pts) { $xy += ca $p[0] $p[1] }
    if ($bd.side -eq 0) { $y0 = - $bd.z0 / 1000; $y1 = - $bd.z1 / 1000 } else { $y0 = $tPCB + $bd.z0 / 1000; $y1 = $tPCB + $bd.z1 / 1000 }
    $r = [SwBuild]::PolyExtrude($d, [double[]]$xy, $y0, $y1, "Body $i")
    if ($r -match 'ok') { $ok++ } else { $fail++ }
  }
  $log += "carrier bodies built: $ok, failed: $fail; Nano socket height: $socketH mm"
  $log += "CARRIER: " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "arduino_motor_carrier")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "arduino_motor_carrier.stl"))
  [SwBuild]::Close($d)

  # ================= Nano 33 IoT =================
  $tNano = 0.0016
  $log += [SwBuild]::NewPartFile($nanoPath); $d = [SwTools]::OpenEditable($nanoPath)
  $xy = @(); foreach ($p in $J.nano.outline) { $xy += na $p[0] $p[1] }
  $log += [SwBuild]::PolyExtrude($d, [double[]]$xy, 0, $tNano, "PCB")
  $h = @(); foreach ($p in $J.nano.holes) { $h += (na $p[0] $p[1]) + ($J.nano.holeD / 1000) }
  $log += [SwBuild]::HolesThrough($d, [double[]]$h, "Corner holes")
  foreach ($bx in $J.nano.boxes) {
    $x0 = $bx.x - $bx.L / 2; $x1 = $bx.x + $bx.L / 2; $yA = $bx.y - $bx.W / 2; $yB = $bx.y + $bx.W / 2
    $xy = (na $x0 $yA) + (na $x1 $yA) + (na $x1 $yB) + (na $x0 $yB)
    $null = [SwBuild]::PolyExtrude($d, [double[]]$xy, 0, - $bx.H / 1000, $bx.name)
  }
  # two 1x15 male pin headers on the back side: plastic strip 2.54 wide, 2.5 tall (pins omitted)
  foreach ($ry in $J.nano.headerRowsY) {
    $xy = (na 2.54 ($ry - 1.27)) + (na 40.64 ($ry - 1.27)) + (na 40.64 ($ry + 1.27)) + (na 2.54 ($ry + 1.27))
    $log += [SwBuild]::PolyExtrude($d, [double[]]$xy, $tNano, $tNano + 0.0025, "Header row y=$ry")
  }
  $log += "NANO: " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "arduino_nano33iot")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "arduino_nano33iot.stl"))
  [SwBuild]::Close($d)

  if ($PartsOnly) { throw "PARTS_ONLY_DONE" }
  # ================= assembly =================
  $asm = Join-Path $np "walker assy opt ABS.SLDASM"
  # 1) re-point every custom part to its copy in this project folder (assembly closed while doing so)
  $a = [SwTools]::OpenEditable($asm)
  $paths = [SwBuild]::ComponentPaths($a)
  [SwTools]::CloseAll()
  foreach ($p in $paths) {
    $local = Join-Path $np ([IO.Path]::GetFileName($p))
    if ((Test-Path $local) -and ($p -ne $local)) { $log += [SwBuild]::Repoint($asm, $p, $local) }
  }
  # 2) swap the block models for the real boards (skipped if an earlier run already did)
  $a = [SwTools]::OpenEditable($asm)
  $log += [SwBuild]::Replace($a, "kit Nano Motor Carrier (simplified)-1", $carrierPath)
  $log += [SwBuild]::Replace($a, "kit Nano 33 IoT (simplified)-1", $nanoPath)
  # Nano under the carrier sockets: socket centre is at carrier (Altium) (25.0, 39.5) -> X offset -0.5 mm
  $nanoY = (872.9 - $socketH - 2.5 - $tNano * 1000) / 1000
  $log += [SwBuild]::Move($a, "Arduino Nano 33 IoT ABX00027-1", 0.6874, $nanoY, 1.3032)
  $log += "Nano origin Y = $([math]::Round($nanoY * 1000, 2)) mm"
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwTools]::ExportViews($a, $np, "assembly_opt_abs")
  $log += [SwBuild]::SaveAs($a, $asm)
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "build_vendor_boards_log.txt")
