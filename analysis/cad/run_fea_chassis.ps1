# run_fea_chassis.ps1 - ABS linear-static FEA of the chassis motor mounts: rev C vs rev C light
# (SolidWorks hidden; throw-away copies in cad\fea, nothing saved). Chassis frame (mm): X lateral, Y up, Z fore-aft.
# Hip servos are held by their 2 ear screws (1.6 mm holes, r 0.8) in each side wall (X +-41..46).
#   A  hip servo stall x 1.5 = 0.41 N m about the right servo's ear-hole axis (along X), left servo's ear holes fixed:
#      the hip torque has to go from one side wall to the other through the front/back walls and floor (box torsion)
#   B  hip servo stall x 1.5 reacted the other way (left loaded, right fixed) - should mirror A
#   C  battery on the drop bracket, 5 N down on the floor's centre screw hole (r 1.7), all 4 ear holes fixed
#      (57 g battery + bracket at about 9 g)
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll", "$swDir\api\redist\SolidWorks.Interop.cosworks.dll")
Add-Type -Path $refs
$src = (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwFea.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')
$src = "using SolidWorks.Interop.cosworks;`nusing System.Collections.Generic;`n" + $src
Add-Type -TypeDefinition $src -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$fd = Join-Path $PSScriptRoot "fea"; New-Item -ItemType Directory -Force $fd | Out-Null
Copy-Item "$np\arduino chassis revC battery screw.SLDPRT" "$fd\chassis_revC.SLDPRT" -Force
Copy-Item "$np\arduino chassis revC light.SLDPRT" "$fd\chassis_revC_light.SLDPRT" -Force
$earR = "0.75,0.85,-25,25,30,60"      # right side wall ear holes
$earL = "0.75,0.85,-25,25,-60,-30"    # left side wall ear holes
$ctr  = "1.65,1.75,-1,1,-3,3"         # floor centre screw hole
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  foreach ($v in "revC", "revC_light") {
    $p = "$fd\chassis_$v.SLDPRT"
    $log += [SwFea]::Run($p, "A hip torque R $v", $earL, "torque", $earR, 0.41, 1.5)
    $log += [SwFea]::Run($p, "B hip torque L $v", $earR, "torque", $earL, 0.41, 1.5)
    $log += [SwFea]::Run($p, "C battery 5N $v", "$earL;$earR", "forceY", $ctr, -5.0, 1.5)
  }
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath "$fd\fea_chassis_results.txt"
