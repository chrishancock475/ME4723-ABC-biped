# build_viewer_cn.ps1 - inject CN's gait data and CAD meshes (assembly coordinates) into the viewer page
$here = $PSScriptRoot; $cn = Split-Path $here
$t = Get-Content "$here\viewer_cn_template.html" -Raw -Encoding UTF8
$data = Get-Content "$cn\analysis\results\viewer_data.json" -Raw -Encoding UTF8
$sa = "$cn\stl_assembly"; $np = "C:\Users\drago\Documents\ME4723 Biped Analysis\analysis\cad\new_parts"
$stl = [ordered]@{
  chassis = "$sa\Chassis-1.stl"; sideA = "$sa\MotorSideChassis-1.stl"; sideB = "$sa\MirrorMotorSideChassis-3.stl"
  hipServoA = "$sa\ServoMotor_2-1.stl"; hipServoB = "$sa\ServoMotor_2-2.stl"
  thighA = "$sa\Thigh-2.stl"; thighB = "$sa\Thigh-1.stl"; stabA = "$sa\ServO2_Stabilizer-1.stl"; stabB = "$sa\ServO2_Stabilizer-2.stl"
  axleA = "$sa\Shin_Axle-2.stl"; axleB = "$sa\Shin_Axle-1.stl"
  shinA = "$sa\Foot-3__Ankle-Connector-1.stl"; shinB = "$sa\Foot-1__Ankle-Connector-1.stl"
  footA = "$sa\Foot-3__ROBOT_FOOT_1-1.stl"; footB = "$sa\Foot-1__ROBOT_FOOT_1-1.stl"
  fixerA = "$sa\Foot-3__Foot_stabby_fixer-1.stl"; fixerB = "$sa\Foot-1__Foot_stabby_fixer-1.stl"
  carrier = "$np\arduino_motor_carrier.STL"; nano = "$np\arduino_nano33iot.STL"; batt = "$np\kit_18650.STL"
}
$parts = foreach ($k in $stl.Keys) { '"' + $k + '":"' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($stl[$k])) + '"' }
$out = $t.Replace('/*__DATA__*/null', $data.Trim()).Replace('/*__STL__*/null', '{' + ($parts -join ',') + '}')
[IO.File]::WriteAllText("$here\walking_viewer_cn.html", $out, (New-Object Text.UTF8Encoding $false))
"walking_viewer_cn.html: {0:N0} bytes" -f (Get-Item "$here\walking_viewer_cn.html").Length
