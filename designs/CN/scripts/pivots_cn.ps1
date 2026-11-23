# pivots_cn.ps1 - read-only: holes/shafts in assembly coordinates, mates, top-level transforms
$root = "C:\Users\drago\Documents\ME4723 Biped Analysis"
$src  = "$root\designs\CN\cad_original\ABC_ASSEMBLY_V8_1026_CN"
$out  = "$root\designs\CN\inspection"
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$cs = (Get-Content "$root\analysis\cad\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwCN.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')
$cs = "using System.Collections.Generic;`n" + $cs
Add-Type -TypeDefinition $cs -ReferencedAssemblies $refs
[SwTools]::Connect($false) | Out-Null
$asm = "$src\BIPED ASSEMBLY.SLDASM"
try {
  [SwCN]::Cylinders($asm, 20) | Out-File "$out\cad_pivots.txt" -Encoding utf8
  [SwCN]::Mates($asm) | Out-File "$out\mates.txt" -Encoding utf8
  [SwTools]::ComponentTransformsJson($asm) | Out-File "$out\assembly_transforms.json" -Encoding utf8
} catch { "ERROR: $($_.Exception.Message)" }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
