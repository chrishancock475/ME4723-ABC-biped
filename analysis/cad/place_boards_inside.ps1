# place_boards_inside.ps1 - Motor Carrier inside the chassis on the 2 mm hole ledge (74.6 x 44.6 pattern),
# components facing up; Nano 33 IoT plugged into its sockets on top; 18650 holder moved under the floor.
# Chassis (assembly mm): floor underside Y 877.5, cavity floor Y 882.5, hole ledge top Y 884.5,
# cavity 82 x 52 mm centred on X 687.9 / Z 1303.2. Only the assembly copy is written.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$cs = (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + $cs) -ReferencedAssemblies $refs
$asm = Join-Path $PSScriptRoot "new_parts\walker assy opt ABS.SLDASM"
$flip = [double[]]@(1, 0, 0, 0, -1, 0, 0, 0, -1)          # 180 deg about X: component side faces up
$ledge = 884.5; $tPCB = 1.6; $socketH = 9.0; $gap = 0.3; $hdr = 2.5
$carrierY = $ledge + $tPCB                                   # part y=0 (component face) after the flip
$nanoY = $carrierY + $socketH + $gap + $hdr + $tPCB          # Nano component face after the flip
$battY = 877.5 - 0.5 - 19.9 + 9.95                           # holder under the floor (bbox-centre convention not used here)
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  $a = [SwTools]::OpenEditable($asm)
  $log += [SwBuild]::Place($a, "Arduino Nano Motor Carrier ABX00041-1", $flip, 0.6879, $carrierY / 1000, 1.3032)
  $log += [SwBuild]::Place($a, "Arduino Nano 33 IoT ABX00027-1", $flip, 0.6874, $nanoY / 1000, 1.3032)
  # battery: part origin at holder bottom; cell top (+19.9 mm) 0.5 mm under the floor underside
  $log += [SwBuild]::Place($a, "kit 18650 in holder (simplified)-1", [double[]]@(1, 0, 0, 0, 1, 0, 0, 0, 1), 0.6879, (877.5 - 0.5 - 19.9) / 1000, 1.3032)
  $log += "carrier component face Y = $carrierY mm (board sits on the ledge at $ledge), Nano component face Y = $nanoY mm, battery holder bottom Y = $(877.5 - 0.5 - 19.9) mm"
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwTools]::ExportViews($a, (Split-Path $asm), "assembly_opt_abs")
  $log += [SwBuild]::SaveAs($a, $asm)
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "place_boards_inside_log.txt")
