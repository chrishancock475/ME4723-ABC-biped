# dump_transforms.ps1 - component placements of the smaller-motor assembly (read-only) -> JSON
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) -ReferencedAssemblies $refs
[SwTools]::Connect($false) | Out-Null
try {
  $j = [SwTools]::ComponentTransformsJson("C:\Users\drago\Documents\capstone 3d printed parts\arduino walker smaller motor robot assembly.SLDASM")
  Set-Content -Path "$PSScriptRoot\assembly_transforms.json" -Value $j -Encoding UTF8
  $j
} finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
