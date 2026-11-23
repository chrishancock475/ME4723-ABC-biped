# inspect_cn.ps1 - read-only inspection of CN's design (parts, assemblies, holes/shafts, transforms)
$root = "C:\Users\drago\Documents\ME4723 Biped Analysis"
$src  = "$root\designs\CN\cad_original"
$out  = "$root\designs\CN\inspection"
New-Item -ItemType Directory -Force $out | Out-Null
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition (Get-Content "$root\analysis\cad\SwTools.cs" -Raw) -ReferencedAssemblies $refs
[SwTools]::Connect($false) | Out-File "$out\cad_inspection.txt" -Encoding utf8
try {
  $files = Get-ChildItem $src -Include *.SLDPRT, *.SLDASM -Recurse | Sort-Object Extension, Name
  foreach ($f in $files) {
    try { [SwTools]::Inspect($f.FullName, $f.Extension -eq '.SLDPRT') | Out-File "$out\cad_inspection.txt" -Append -Encoding utf8 }
    catch { "=== $($f.Name): $($_.Exception.Message)" | Out-File "$out\cad_inspection.txt" -Append -Encoding utf8 }
  }
  [SwTools]::CloseAll()
  [SwTools]::Cylinders("$src\BIPED ASSEMBLY.SLDASM", 15) | Out-File "$out\cad_pivots.txt" -Encoding utf8
  [SwTools]::CloseAll()
  [SwTools]::ComponentTransformsJson("$src\BIPED ASSEMBLY.SLDASM") | Out-File "$out\assembly_transforms.json" -Encoding utf8
} finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
"done"
