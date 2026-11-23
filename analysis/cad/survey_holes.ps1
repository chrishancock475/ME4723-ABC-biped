# survey_holes.ps1 - read-only: every cylindrical face up to 3 mm radius in walker assy revG (assembly mm)
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) -ReferencedAssemblies $refs
[SwTools]::Connect($false) | Out-Null
try { [SwTools]::Cylinders((Join-Path $PSScriptRoot "new_parts\walker assy revG.SLDASM"), 3.0) | Out-File "$PSScriptRoot\survey_holes_log.txt" -Encoding utf8 }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
