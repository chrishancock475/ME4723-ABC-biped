# build_viewer_cn_stable.ps1 - stable CN design (rocker-tab feet) walking viewer
$here = $PSScriptRoot; $cn = Split-Path $here
$t = Get-Content "$here\viewer_cn_stable_template.html" -Raw -Encoding UTF8
$data = Get-Content "$cn\analysis\results_rocker\viewer_data.json" -Raw -Encoding UTF8
$sa = "$cn\stl_stable_assembly"; $np = "C:\Users\drago\Documents\ME4723 Biped Analysis\analysis\cad\new_parts"
$stl = [ordered]@{
  chassis = "$sa\Chassis-1.stl"; sideA = "$sa\MotorSideChassis-1.stl"; sideB = "$sa\MirrorMotorSideChassis-3.stl"
  hipServoA = "$sa\ServoMotor_2-1.stl"; hipServoB = "$sa\ServoMotor_2-2.stl"
  thighA = "$sa\Thigh_stable-2.stl"; thighB = "$sa\Thigh_stable-1.stl"; stabA = "$sa\ServO2_Stabilizer-1.stl"; stabB = "$sa\ServO2_Stabilizer-2.stl"
  axleA = "$sa\Shin_Axle-2.stl"; axleB = "$sa\Shin_Axle-1.stl"
  shinA = "$sa\CN_shin_bar_stable-1.stl"; shinB = "$sa\CN_shin_bar_stable-2.stl"
  footA = "$sa\CN_rocker_tab_foot-1.stl"; footB = "$sa\CN_rocker_tab_foot-2.stl"
  carrier = "$np\arduino_motor_carrier.STL"; nano = "$np\arduino_nano33iot.STL"; batt = "$np\kit_18650.STL"
}
$parts = foreach ($k in $stl.Keys) { '"' + $k + '":"' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($stl[$k])) + '"' }
$out = $t.Replace('/*__DATA__*/null', $data.Trim()).Replace('/*__STL__*/null', '{' + ($parts -join ',') + '}')
[IO.File]::WriteAllText("$here\walking_viewer_cn_stable.html", $out, (New-Object Text.UTF8Encoding $false))
"walking_viewer_cn_stable.html: {0:N0} bytes" -f (Get-Item "$here\walking_viewer_cn_stable.html").Length
