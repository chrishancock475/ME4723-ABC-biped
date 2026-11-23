# pivots.ps1 - list holes/shafts (cylindrical faces) of the smaller-motor assembly, read-only
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) -ReferencedAssemblies $refs
[SwTools]::Connect($false)
try {
  [SwTools]::Cylinders("C:\Users\drago\Documents\capstone 3d printed parts\arduino walker smaller motor robot assembly.SLDASM", 12) |
    Tee-Object -FilePath "$PSScriptRoot\cad_pivots.txt"
} finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
