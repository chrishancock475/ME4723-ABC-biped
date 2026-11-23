# run_fea.ps1 - ABS linear-static FEA, original vs optimized links (SolidWorks hidden, nothing saved)
# Loads (W = 3.68 N robot weight):
#   Shin A  footfall in single support: 2W x (43.5/38) = 8.43 N on the tab top (moment-matched), knee horn fixed
#   Shin B  fall: 3W = 11.04 N normal on the 200 mm rocker sole, knee horn fixed
#   Thigh A sideways bending: 6.7 N along part Y at the knee bore (2W x 57.5 mm / 63 mm lever), hip horn fixed
#   Thigh B knee servo stall x1.5: 0.41 N m torque on the knee bore, hip horn fixed
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll", "$swDir\api\redist\SolidWorks.Interop.cosworks.dll")
Add-Type -Path $refs
$src = (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwFea.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')
$src = "using SolidWorks.Interop.cosworks;`nusing System.Collections.Generic;`n" + $src
Add-Type -TypeDefinition $src -ReferencedAssemblies $refs
$team = "C:\Users\drago\Documents\capstone 3d printed parts"
$np = Join-Path $PSScriptRoot "new_parts"
$fd = Join-Path $PSScriptRoot "fea"; New-Item -ItemType Directory -Force $fd | Out-Null
# work only on throw-away copies
Copy-Item "$team\thigh linkage.SLDPRT" "$fd\thigh_orig.SLDPRT" -Force
Copy-Item "$np\thigh linkage opt.SLDPRT" "$fd\thigh_opt.SLDPRT" -Force
Copy-Item "$np\shin and foot linkage ch3 rocker tab.SLDPRT" "$fd\shin_orig.SLDPRT" -Force
Copy-Item "$np\shin and foot ch4 opt.SLDPRT" "$fd\shin_opt.SLDPRT" -Force
$hipFix  = "0.5,4.0,80,125"          # thigh: horn pattern + hub + bore around the hip (z = 100)
$kneeFix = "0.5,4.0,80,125"          # shin: horn pattern + hub + bore around the knee (z = 100)
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  foreach ($v in "orig", "opt") {
    $log += [SwFea]::Run("$fd\shin_$v.SLDPRT",  "Shin A $v",  $kneeFix, "normal", "195.5,196.5,-1000,1000", 8.43, 1.2)
    $log += [SwFea]::Run("$fd\shin_$v.SLDPRT",  "Shin B $v",  $kneeFix, "normal", "199.5,200.5,-1000,1000", 11.04, 1.2)
    $log += [SwFea]::Run("$fd\thigh_$v.SLDPRT", "Thigh A $v", $hipFix,  "forceY", "2.9,3.1,-5,5", 6.7, 1.0)
    $log += [SwFea]::Run("$fd\thigh_$v.SLDPRT", "Thigh B $v", $hipFix,  "torque", "2.9,3.1,-5,5", 0.41, 1.0)
  }
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath "$fd\fea_results.txt"
