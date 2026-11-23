# build_stable_asm.ps1 - "BIPED ASSEMBLY CN stable.SLDASM": copy of the kit-electronics assembly copy with
#   - Thigh.SLDPRT re-pointed to Thigh stable.SLDPRT (strap rib)
#   - CN's Foot-1 / Foot-3 subassemblies (Ankle-Connector + flat ROBOT_FOOT_1) suppressed, replaced by
#     CN shin bar stable + CN rocker tab foot on each leg (one part for both legs, turned 180 deg for the -x leg)
#   - electronics stack moved 28.2 mm rearward (+z) so the robot COM sits under the hip axis
$root = "C:\Users\drago\Documents\ME4723 Biped Analysis"; $cp = "$root\designs\CN\cad_copy"
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$cs = (Get-Content "$root\analysis\cad\SwTools.cs" -Raw) + "`n" + ((Get-Content "$root\analysis\cad\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '') + "`n" + ((Get-Content "$PSScriptRoot\SwCNBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')
Add-Type -TypeDefinition $cs -ReferencedAssemblies $refs
$src = "$cp\BIPED ASSEMBLY CN kit electronics.SLDASM"; $asm = "$cp\BIPED ASSEMBLY CN stable.SLDASM"
Copy-Item $src $asm -Force
$uy = 0.96040; $uz = 0.27860; $kx = 0.0459; $ky = 1.0011; $kz = 1.3159; $L2 = 0.1514
$sy = $ky + $L2*$uy; $sz = $kz + $L2*$uz
$shinA = [double[]](1,0,0, 0,$uy,$uz, 0,-$uz,$uy);  $shinB = [double[]](-1,0,0, 0,$uy,$uz, 0,$uz,-$uy)
$footA = [double[]](0,$uz,-$uy, 1,0,0, 0,-$uy,-$uz); $footB = [double[]](0,-$uz,$uy, -1,0,0, 0,-$uy,-$uz)
$RB = [double[]](0,0,1, 0,-1,0, 1,0,0); $dz = 0.0282
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  $log += [SwBuild]::Repoint($asm, "$cp\Thigh.SLDPRT", "$cp\Thigh stable.SLDPRT")
  $a = [SwTools]::OpenEditable($asm)
  $log += [SwBuild]::Suppress($a, "Foot-1"); $log += [SwBuild]::Suppress($a, "Foot-3")
  $parts = @(@("$cp\CN shin bar stable.SLDPRT", $shinA, @($kx, $ky, $kz)), @("$cp\CN shin bar stable.SLDPRT", $shinB, @(-$kx, $ky, $kz)),
             @("$cp\CN rocker tab foot.SLDPRT", $footA, @($kx, $sy, $sz)), @("$cp\CN rocker tab foot.SLDPRT", $footB, @(-$kx, $sy, $sz)))
  foreach ($p in $parts) {
    $r = [SwBuild]::Add($a, $p[0], $p[2][0], $p[2][1], $p[2][2]); $log += $r
    $log += [SwCNBuild]::SetXf($a, ($r -replace '^added ', ''), $p[1], [double[]]$p[2])
  }
  $log += [SwCNBuild]::SetXf($a, "kit 18650 in holder (simplified)-1", $RB, [double[]](0, 0.9867, (1.3636 + $dz)))
  $log += [SwCNBuild]::SetXf($a, "Arduino Nano Motor Carrier ABX00041-1", $RB, [double[]](0, 0.9930, (1.3636 + $dz)))
  $log += [SwCNBuild]::SetXf($a, "Arduino Nano 33 IoT ABX00027-1", $RB, [double[]](0, 1.0064, (1.3631 + $dz)))
  $log += "references:"; $log += [SwCNBuild]::AllComponentPaths($a)
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwBuild]::Save($a)
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath "$cp\build_stable_asm_log.txt"


