# build_assembly_opt.ps1 - copy of the smaller-motor assembly with optimized ABS links, rocker-tab feet,
# and the kit electronics (Nano Motor Carrier + Nano 33 IoT under the chassis floor, 18650 on the floor).
# Only the new assembly copy is written.
param([double]$battZ = 12.0)
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ((Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
$team = "C:\Users\drago\Documents\capstone 3d printed parts"
$out = Join-Path $PSScriptRoot "new_parts"
$asm = Join-Path $out "walker assy opt ABS.SLDASM"
Copy-Item "$team\arduino walker smaller motor robot assembly.SLDASM" $asm -Force
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  $d = [SwTools]::OpenEditable($asm)
  $log += [SwBuild]::Replace($d, "thigh linkage-1", (Join-Path $out "thigh linkage opt.SLDPRT"))
  $log += [SwBuild]::Replace($d, "shin and foot linkage ch2-1", (Join-Path $out "shin and foot ch4 opt.SLDPRT"))
  $log += [SwBuild]::Suppress($d, "ServoMotor 2-4")
  # assembly coordinates in metres (X lateral, Y up, Z fore-aft); chassis floor underside Y = 877.5 mm.
  # AddComponent5 places the part's BOUNDING-BOX CENTRE at the given point, so each Y below is
  # (wanted origin height) + (bbox centre offset of that part).
  # Motor Carrier: board top 3 mm below the floor -> origin 872.9 mm, bbox centre -3.45 mm
  $log += [SwBuild]::Add($d, (Join-Path $out "kit Nano Motor Carrier (simplified).SLDPRT"), 0.6879, 0.86945, 1.3032)
  # Nano 33 IoT: plugged into the carrier's headers below it -> origin 862.8 mm, bbox centre -0.2 mm
  $log += [SwBuild]::Add($d, (Join-Path $out "kit Nano 33 IoT (simplified).SLDPRT"), 0.6879, 0.8626, 1.3032)
  # 18650 holder on the chassis floor (floor top assumed 882.5 mm) -> bbox centre +9.95 mm
  $log += [SwBuild]::Add($d, (Join-Path $out "kit 18650 in holder (simplified).SLDPRT"), 0.6879, 0.89245, 1.3032 + $battZ / 1000)
  $log += [SwBuild]::MateErrors($d)
  $log += [SwBuild]::Interference($d)
  $log += [SwTools]::ExportViews($d, $out, "assembly_opt_abs")
  $log += [SwBuild]::SaveAs($d, $asm)
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "build_assembly_opt_log.txt")
