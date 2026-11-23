# inspect_cn2.ps1 - read-only: full component tree, holes/shafts, mates, pictures and part STLs of CN's design
$root = "C:\Users\drago\Documents\ME4723 Biped Analysis"
$src  = "$root\designs\CN\cad_original\ABC_ASSEMBLY_V8_1026_CN"
$out  = "$root\designs\CN\inspection"
$img  = "$root\designs\CN\inspection\images"
$stl  = "$root\designs\CN\stl_parts"
New-Item -ItemType Directory -Force $img, $stl | Out-Null
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$cs = (Get-Content "$root\analysis\cad\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwCN.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')
$cs = "using System.Collections.Generic;`n" + $cs
Add-Type -TypeDefinition $cs -ReferencedAssemblies $refs
[SwTools]::Connect($false) | Out-Null
$asm = "$src\BIPED ASSEMBLY.SLDASM"
$log = "$out\inspect2_log.txt"; "start $(Get-Date)" | Out-File $log -Encoding utf8
function Step($name, [scriptblock]$b) { try { & $b } catch { "ERROR in ${name}: $($_.Exception.Message)" | Out-File $log -Append -Encoding utf8 } }
try {
  Step "tree"  { [SwCN]::Tree($asm) | Out-File "$out\assembly_tree.txt" -Encoding utf8 }
  Step "cyl"   { [SwCN]::Cylinders($asm, 15) | Out-File "$out\cad_pivots.txt" -Encoding utf8 }
  Step "mates" { [SwCN]::Mates($asm) | Out-File "$out\mates.txt" -Encoding utf8 }
  Step "xf"    { [SwTools]::ComponentTransformsJson($asm) | Out-File "$out\assembly_transforms.json" -Encoding utf8 }
  Step "asmimg" { $d = [SwTools]::OpenReadOnly($asm); [SwTools]::ExportViews($d, $img, "BIPED_ASSEMBLY") | Out-File $log -Append -Encoding utf8; [SwTools]::CloseAll() }
  foreach ($p in Get-ChildItem $src -Filter *.SLDPRT) {
    $bn = $p.BaseName -replace ' ', '_'
    Step $p.Name { [SwTools]::ExportViews(([SwTools]::OpenReadOnly($p.FullName)), $img, $bn) | Out-Null; [SwTools]::CloseAll()
                   [SwTools]::ExportStlFine($p.FullName, "$stl\$bn.stl") | Out-File $log -Append -Encoding utf8 }
  }
} finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
"end $(Get-Date)" | Out-File $log -Append -Encoding utf8
