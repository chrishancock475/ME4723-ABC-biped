# tess_stable.ps1 - STLs of the stable CN design: every component in assembly coordinates + new parts in part coordinates
$root = "C:\Users\drago\Documents\ME4723 Biped Analysis"; $cp = "$root\designs\CN\cad_copy"
$sa = "$root\designs\CN\stl_stable_assembly"; $sp = "$root\designs\CN\stl_print_stable"
New-Item -ItemType Directory -Force $sa, $sp | Out-Null
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$cs = (Get-Content "$root\analysis\cad\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwTess.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')
$cs = "using System.IO;`nusing System.Collections.Generic;`n" + $cs
Add-Type -TypeDefinition $cs -ReferencedAssemblies $refs
[SwTools]::Connect($false) | Out-Null
$log = @()
try {
  $log += [SwTess]::Components("$cp\BIPED ASSEMBLY CN stable.SLDASM", $sa); [SwTools]::CloseAll()
  $log += [SwTess]::PartBodies("$cp\CN rocker tab foot.SLDPRT", "$sp\CN_rocker_tab_foot.stl")
  $log += [SwTess]::PartBodies("$cp\CN shin bar stable.SLDPRT", "$sp\CN_shin_bar_stable.stl")
  $log += [SwTess]::PartBodies("$cp\Thigh stable.SLDPRT", "$sp\Thigh_stable_with_servo_body.stl")
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath "$sa\tess_log.txt"
