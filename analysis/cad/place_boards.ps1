# place_boards.ps1 - final placement of the Arduino boards in "walker assy opt ABS.SLDASM"
# Motor Carrier on 5 mm standoffs under the chassis floor (floor underside Y = 877.5 mm, so board
# component-side face at 870.9 mm); Nano 33 IoT plugged into its 9 mm sockets with a 0.2 mm gap.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ((Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
$asm = Join-Path $PSScriptRoot "new_parts\walker assy opt ABS.SLDASM"
$carrierY = 870.9; $socketH = 9.0; $tNano = 1.6
$nanoY = $carrierY - $socketH - 0.3 - 2.5 - $tNano      # 0.3 mm gap: the analog socket sits a hair taller
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  $a = [SwTools]::OpenEditable($asm)
  $log += [SwBuild]::Move($a, "Arduino Nano Motor Carrier ABX00041-1", 0.6879, $carrierY / 1000, 1.3032)
  $log += [SwBuild]::Move($a, "Arduino Nano 33 IoT ABX00027-1", 0.6874, $nanoY / 1000, 1.3032)
  $log += "carrier component face Y = $carrierY mm, Nano origin Y = $nanoY mm"
  $log += "component files:"; $log += [SwBuild]::ComponentPaths($a) | % { "  $_" }
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwTools]::ExportViews($a, (Split-Path $asm), "assembly_opt_abs")
  $log += [SwBuild]::SaveAs($a, $asm)
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "place_boards_log.txt")
