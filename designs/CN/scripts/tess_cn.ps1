# tess_cn.ps1 - read-only: per-component STLs in assembly coordinates + Thigh part bodies
$root = "C:\Users\drago\Documents\ME4723 Biped Analysis"
$src  = "$root\designs\CN\cad_original\ABC_ASSEMBLY_V8_1026_CN"
$out  = "$root\designs\CN\stl_assembly"
New-Item -ItemType Directory -Force $out | Out-Null
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$cs = (Get-Content "$root\analysis\cad\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwTess.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')
$cs = "using System.IO;`nusing System.Collections.Generic;`n" + $cs
Add-Type -TypeDefinition $cs -ReferencedAssemblies $refs
[SwTools]::Connect($false) | Out-Null
$log = "$out\tess_log.txt"
try {
  [SwTess]::Components("$src\BIPED ASSEMBLY.SLDASM", $out) | Out-File $log -Encoding utf8
  [SwTools]::CloseAll()
  "Thigh.SLDPRT bodies:" | Out-File $log -Append -Encoding utf8
  [SwTess]::PartBodies("$src\Thigh.SLDPRT", "$root\designs\CN\stl_parts\Thigh.stl") | Out-File $log -Append -Encoding utf8
} catch { "ERROR: $($_.Exception.Message)" | Out-File $log -Append -Encoding utf8 }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
Get-Content $log
