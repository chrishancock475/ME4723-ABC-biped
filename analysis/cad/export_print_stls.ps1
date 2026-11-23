# export_print_stls.ps1 - fine-quality STLs (mm, binary) of the printed parts of the optimized design.
# Parts are opened read-only; only the STL files are written.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$out = Join-Path (Split-Path (Split-Path $PSScriptRoot)) "STL for printing"
New-Item -ItemType Directory -Force $out | Out-Null
$parts = [ordered]@{
  "thigh linkage opt (print 2).stl"       = Join-Path $np "thigh linkage opt.SLDPRT"
  "shin and foot ch4 opt (print 2).stl"   = Join-Path $np "shin and foot ch4 opt.SLDPRT"
  "arduino chassis (print 1).stl"         = "C:\Users\drago\Documents\capstone 3d printed parts\arduino chassis.SLDPRT"
}
[SwTools]::Connect($false) | Out-Null
try { foreach ($k in $parts.Keys) { [SwTools]::ExportStlFine($parts[$k], (Join-Path $out $k)) } }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
