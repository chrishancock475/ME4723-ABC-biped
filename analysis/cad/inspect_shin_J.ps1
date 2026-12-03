# inspect_shin_J.ps1 - read-only look at 105-J (features, box) before the nested-feet shins are built from copies of it.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) -ReferencedAssemblies $refs
$p = Join-Path $PSScriptRoot "new_parts\105-J shin and foot continuous bar.SLDPRT"
$out = @()
[SwTools]::Connect($false) | Out-Null
try { $out += [SwTools]::Inspect($p, $false) } catch { $out += "ERROR: $_" }
finally { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() }
$out | Out-File (Join-Path $PSScriptRoot "inspect_shin_J_log.txt") -Encoding utf8
$out
