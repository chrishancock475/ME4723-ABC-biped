# check_xt30_plug.ps1 - fit of the battery lead's MALE XT30 (XT30U-M) in the floor opening under the flipped board XT30.
# Plug envelope (conservative, larger than every vendor figure: 10.59 x 5.29 measured, 11 x 6 rounded): 11.0 mm (Z, along
# the connector) x 6.0 mm (X) x 16.7 mm long. Fully mated: its top 5 mm above the board connector's face
# (face at chassis Y -6.6, so the plug reaches Y -1.6, i.e. 3.4 mm up into the 5 mm floor opening).
# Board XT30 centre (chassis frame): X -37.10, Z -12.22. Adds "XT30 male plug envelope" to rev D and checks interference.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$plug = Join-Path $np "XT30 male plug envelope.SLDPRT"
$asm = Join-Path $np "walker assy revD.SLDASM"
function mm([double[]]$v) { ,($v | ForEach-Object { $_ / 1000.0 }) }
$W = 6.0; $L = 11.0; $LEN = 16.7; $ENG = 5.0
$X0 = 687.859; $Y0 = 882.472; $Z0 = 1303.230; $cx = -37.10; $cz = -12.22; $face = -6.6
$log = @("plug envelope $L x $W x $LEN mm; mated top at chassis Y $($face + $ENG); opening X -40.60..-33.45 (7.15), Z -18.30..-6.02 (12.28)")
$log += "clearance per side to the opening: along Z $('{0:F2}' -f ((12.28 - $L) / 2)) mm, along X $('{0:F2}' -f ((7.15 - $W) / 2)) mm (opening centre X -37.03 Z -12.16)"
[SwTools]::Connect($false) | Out-Null
try {
  if (-not (Test-Path $plug)) {
    $log += [SwBuild]::NewPartFile($plug); $d = [SwTools]::OpenEditable($plug)
    $log += [SwBuild]::RectsTop($d, (mm @(-($W / 2), -($L / 2), ($W / 2), ($L / 2))), $LEN / 1000, $true, "Plug envelope")
    $log += "PLUG: " + [SwBuild]::Report($d); $log += [SwBuild]::Save($d); [SwTools]::CloseAll()
  }
  $a = [SwTools]::OpenEditable($asm)
  $log += [SwBuild]::Add($a, $plug, ($X0 + $cx) / 1000, ($Y0 + $face) / 1000, ($Z0 + $cz) / 1000)
  $log += [SwBuild]::Place($a, "XT30 male plug envelope-1", [double[]]@(1, 0, 0, 0, 1, 0, 0, 0, 1), ($X0 + $cx) / 1000, ($Y0 + $face + $ENG) / 1000, ($Z0 + $cz) / 1000)
  $log += [SwBuild]::Interference($a)
  $log += "(the plug overlapping the board's own XT30 is expected: the male housing slides over the female's front)"
  $log += [SwBuild]::Save($a)
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "check_xt30_plug_log.txt")
