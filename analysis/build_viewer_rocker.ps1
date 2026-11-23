# build_viewer_rocker.ps1 - inject gait data, assembly placements and CAD meshes into the viewer page
$here = $PSScriptRoot
$t = Get-Content "$here\viewer_rocker_template.html" -Raw -Encoding UTF8
$data = Get-Content "$here\results_abs\viewer_data.json" -Raw -Encoding UTF8
$asm = Get-Content "$here\cad\assembly_transforms.json" -Raw -Encoding UTF8
$stl = [ordered]@{
  chassis = "$here\cad\team_parts\chassis.STL"
  servo   = "$here\cad\team_parts\micro_servo.STL"
  thigh   = "$here\cad\team_parts\thigh.STL"
  shin    = "$here\cad\team_parts\shin_foot.STL"
  thighOpt = "$here\cad\new_parts\thigh_opt.STL"
  chassisB = "$here\cad\new_parts\chassis_revB.stl"
  shinOpt = "$here\cad\new_parts\shin_ch5_fillets.stl"
  carrier = "$here\cad\new_parts\arduino_motor_carrier.STL"
  nano    = "$here\cad\new_parts\arduino_nano33iot.STL"
  batt    = "$here\cad\new_parts\kit_18650.STL"
}
$parts = foreach ($k in $stl.Keys) { '"' + $k + '":"' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($stl[$k])) + '"' }
$stlJson = '{' + ($parts -join ',') + '}'
$out = $t.Replace('/*__DATA__*/null', $data.Trim()).Replace('/*__ASM__*/null', $asm.Trim()).Replace('/*__STL__*/null', $stlJson)
[IO.File]::WriteAllText("$here\walking_viewer.html", $out, (New-Object Text.UTF8Encoding $false))
"walking_viewer.html: {0:N0} bytes" -f (Get-Item "$here\walking_viewer.html").Length
