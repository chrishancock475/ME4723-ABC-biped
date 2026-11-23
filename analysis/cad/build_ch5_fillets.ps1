# build_ch5_fillets.ps1 - "shin and foot ch5 opt" = ch4 + a 3 mm fillet where the foot tab meets the foot
# and 3 mm rounded tab-tip corners (stronger root, less snagging in transport). Then swaps ch5 into the
# assembly copy, checks interference and exports the print STL. Only files in this project are written.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$cs = (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + $cs) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$src = Join-Path $np "shin and foot ch4 opt.SLDPRT"
$dst = Join-Path $np "shin and foot ch5 opt fillets.SLDPRT"
$asm = Join-Path $np "walker assy opt ABS.SLDASM"
$stlDir = Join-Path (Split-Path (Split-Path $PSScriptRoot)) "STL for printing"
Copy-Item $src $dst -Force
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  $d = [SwTools]::OpenEditable($dst)
  $log += "BEFORE: " + [SwBuild]::Report($d)
  $log += [SwBuild]::FilletFootTab($d, 0.003, 0.003)
  $log += "AFTER:  " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "shin_ch5_fillets")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "shin_ch5_fillets.stl"))
  [SwBuild]::Close($d)
  $a = [SwTools]::OpenEditable($asm)
  $log += [SwBuild]::Replace($a, "shin and foot ch4 opt-1", $dst)
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwBuild]::SaveAs($a, $asm)
  [SwTools]::CloseAll()
  $log += [SwTools]::ExportStlFine($dst, (Join-Path $stlDir "shin and foot ch5 opt fillets (print 2).stl"))
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "build_ch5_fillets_log.txt")
