# check_interference.ps1 - open the assembly copy read-only-ish and report interferences with bounding boxes (no save).
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
$asm = Join-Path $PSScriptRoot "new_parts\walker assy opt ABS.SLDASM"
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  $a = [SwTools]::OpenEditable($asm)
  $log += [SwBuild]::Interference($a)
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "check_interference_log.txt")
