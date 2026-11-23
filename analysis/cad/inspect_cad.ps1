# inspect_cad.ps1 - read-only report of the team's SolidWorks parts (mass, material, size, dimensions)
param([string]$folder = "C:\Users\drago\Documents\capstone 3d printed parts", [string]$out = "$PSScriptRoot\cad_inspection.txt")
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) -ReferencedAssemblies $refs
[SwTools]::Connect($false) | Tee-Object -FilePath $out
$files = Get-ChildItem $folder -Include *.SLDPRT, *.SLDASM -Recurse | Sort-Object Extension, Name
foreach ($f in $files) {
  try { [SwTools]::Inspect($f.FullName, $f.Extension -eq '.SLDPRT') | Tee-Object -FilePath $out -Append }
  catch { "=== $($f.Name): $($_.Exception.Message)" | Tee-Object -FilePath $out -Append }
}
[SwTools]::CloseAll()
