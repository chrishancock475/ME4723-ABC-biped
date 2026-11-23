# build_cn_copy.ps1 - COPY of CN's assembly with the kit electronics placed, then mate + interference check.
# CN's originals (cad_original) are never opened for editing; this works only in designs\CN\cad_copy.
$root = "C:\Users\drago\Documents\ME4723 Biped Analysis"
$orig = "$root\designs\CN\cad_original\ABC_ASSEMBLY_V8_1026_CN"
$cp   = "$root\designs\CN\cad_copy"
$np   = "$root\analysis\cad\new_parts"
$img  = "$root\designs\CN\cad_copy\images"
New-Item -ItemType Directory -Force $cp, $img | Out-Null
Copy-Item "$orig\*" $cp -Force
foreach ($f in "Arduino Nano Motor Carrier ABX00041.SLDPRT", "Arduino Nano 33 IoT ABX00027.SLDPRT", "kit 18650 in holder (simplified).SLDPRT") { Copy-Item "$np\$f" $cp -Force }
Get-ChildItem $cp -File | ForEach-Object { $_.IsReadOnly = $false }
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$cs = (Get-Content "$root\analysis\cad\SwTools.cs" -Raw) + "`n" + ((Get-Content "$root\analysis\cad\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '') + "`n" + ((Get-Content "$PSScriptRoot\SwCNBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')
Add-Type -TypeDefinition $cs -ReferencedAssemblies $refs
$asmIn  = "$cp\BIPED ASSEMBLY.SLDASM"
$asmOut = "$cp\BIPED ASSEMBLY CN kit electronics.SLDASM"
# rotation: board long axis (local x) -> assembly z (fore-aft), component side (local -y) -> assembly +y (down), local z -> x
$R = [double[]](0,0,1, 0,-1,0, 1,0,0)
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  # mate state of CN's ORIGINAL (opened read-only, never saved) for comparison
  $o = [SwTools]::OpenReadOnly("$orig\BIPED ASSEMBLY.SLDASM")
  $log += "ORIGINAL (read-only): " + [SwBuild]::MateErrors($o)
  [SwTools]::CloseAll()
  $a = [SwTools]::OpenEditable($asmIn)
  $paths = [SwCNBuild]::AllComponentPaths($a); $log += "references:"; $log += $paths
  if ($paths -match [regex]::Escape("cad_original")) { throw "copy still references cad_original - aborting" }
  $log += [SwBuild]::Suppress($a, "Arduino_Motor_Carrier_and_Nano-1")
  $c1 = [SwBuild]::Add($a, "$cp\Arduino Nano Motor Carrier ABX00041.SLDPRT", 0, 0.9960, 1.3636); $log += $c1
  $c2 = [SwBuild]::Add($a, "$cp\Arduino Nano 33 IoT ABX00027.SLDPRT", 0, 1.0064, 1.3631); $log += $c2
  $c3 = [SwBuild]::Add($a, "$cp\kit 18650 in holder (simplified).SLDPRT", 0, 0.9767, 1.3636); $log += $c3
  # The tray (46 mm inside, rails at x = +/-8.3, hip servos 16.6 mm apart above) has no room for the 50 mm wide
  # Motor Carrier or the 21 mm holder, so everything hangs UNDER the floor (underside y = 966.6, +y = down):
  # 18650 holder strapped to the floor underside (0.2 mm gap): occupies y 966.8 .. 986.7
  $log += [SwCNBuild]::SetXf($a, ($c3 -replace '^added ', ''), $R, [double[]](0, 0.9867, 1.3636))
  # Motor Carrier below it on standoffs, back face at y 987.0, components facing down
  $log += [SwCNBuild]::SetXf($a, ($c1 -replace '^added ', ''), $R, [double[]](0, 0.9930, 1.3636))
  # Nano plugged into the carrier sockets (same offset as Chris's assembly: 13.4 mm beyond the carrier origin)
  $log += [SwCNBuild]::SetXf($a, ($c2 -replace '^added ', ''), $R, [double[]](0, 1.0064, 1.3631))
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  [SwCNBuild]::HideAllTypes($a)
  $log += [SwTools]::ExportViews($a, $img, "cn_kit_electronics")
  $log += [SwBuild]::SaveAs($a, $asmOut)
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath "$cp\build_cn_copy_log.txt"
