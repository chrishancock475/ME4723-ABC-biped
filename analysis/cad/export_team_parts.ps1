# export_team_parts.ps1 - pictures + STLs of the smaller-motor design parts (read-only)
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) -ReferencedAssemblies $refs
$src = "C:\Users\drago\Documents\capstone 3d printed parts"
$out = Join-Path $PSScriptRoot "team_parts"
New-Item -ItemType Directory -Force $out | Out-Null
[SwTools]::Connect($true)
try {
  [SwTools]::ExportPart("$src\shin and foot linkage ch2.SLDPRT", $out, "shin_foot", $true)
  [SwTools]::ExportPart("$src\thigh linkage.SLDPRT", $out, "thigh", $true)
  [SwTools]::ExportPart("$src\arduino chassis.SLDPRT", $out, "chassis", $true)
  $sv = Get-ChildItem $src -Recurse -Filter "ServoMotor 2.SLDPRT" | Select-Object -First 1
  if (-not $sv) { $sv = Get-ChildItem "C:\Users\drago\Documents" -Recurse -Filter "ServoMotor 2.SLDPRT" -ErrorAction SilentlyContinue | Select-Object -First 1 }
  if ($sv) { "servo part: $($sv.FullName)"; [SwTools]::ExportPart($sv.FullName, $out, "micro_servo", $true) }
} finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
