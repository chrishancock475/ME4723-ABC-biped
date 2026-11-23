# run_revG_sweep.ps1 - rev G controller search: clearance + the 6 robustness tests for each LQR input weight.
#   -Gains  lqrInDeg values; -Extra  extra struct fields for every run (e.g. ",'boardDrop',7"); -Prefix  tag prefix
#   -Tests  subset of nom,mu03,wn45,wn8,s15,s17. Results: results_physics/<Prefix>_l<gain>_<test>/physics_summary.txt
param([double[]]$Gains = @(3.25, 3.5, 3.75, 4.0), [string]$Extra = "", [string]$Prefix = "rG7", [string[]]$Tests = @('nom','mu03','wn45','wn8','s15','s17'),
      [string]$Gait = 'results_bz_70', [double]$Batt = 70, [int]$MaxJobs = 12, [switch]$Clearance, [double]$DesignHz = 0,
      [double]$PwmHz = 50, [double]$QuantDeg = 0.1)
# -PwmHz / -QuantDeg: servo refresh and resolution (carrier firmware 0.2u: -PwmHz 45.8 -QuantDeg 0.09 -Extra ",'linkHz',50")
# -DesignHz: LQR servo model frequency (servoWn) when not the default 6 Hz; the non-servo tests then run with true 6 Hz servos
$an = $PSScriptRoot
if ($DesignHz -gt 0) { $Extra += ",'servoWn',2*pi*$DesignHz" }
$common = "'legScale',0.75,'kneeAtHip',true,'thighMass',0.013,'shinMass',0.0225,'revC',true,'revCLight',true,'revE',true,'revG',true,'ctrlHz',200,'pwmHz',$PwmHz,'quantDeg',$QuantDeg,'ctrlMode','none','lqrOn',true,'battDrop',$Batt,'gaitDir','$Gait'$Extra"
$t6 = ''; if ($DesignHz -gt 0) { $t6 = ",'servoWnTrue',2*pi*6" }
$tdef = @{ nom = $t6; mu03 = ",'mu',0.3$t6"; wn45 = ",'servoWnTrue',2*pi*4.5"; wn8 = ",'servoWnTrue',2*pi*8"; s15 = ",'Tstep',1.5$t6"; s17 = ",'Tstep',1.7$t6" }
$cases = @()
if ($Clearance) { $cases += ,@("$($Prefix)_clr", 'clearance', ",'lqrInDeg',$($Gains[0])") }
foreach ($g in $Gains) { foreach ($t in $Tests) { $cases += ,@("$($Prefix)_l$(($g.ToString('0.00')) -replace '\.','')_$t", 'startstop', ",'lqrInDeg',$g$($tdef[$t])") } }
$jobs = @()
foreach ($c in $cases) {
  while (@(Get-Job -State Running).Count -ge $MaxJobs) { Start-Sleep 5 }
  $call = "physics_tipover_sim('$($c[1])', struct($common$($c[2]),'tag','$($c[0])'))"
  $jobs += Start-Job -ArgumentList $an, $call, $c[0] -ScriptBlock { param($an, $call, $tag) Set-Location $an; matlab -sd $an -batch $call *> "$an\results_physics\$($tag)_console.txt" }
}
$jobs | Wait-Job | Out-Null
$jobs | Remove-Job
foreach ($c in $cases) {
  $f = "$an\results_physics\$($c[0])\physics_summary.txt"
  if (Test-Path $f) { "$($c[0]): " + ((Get-Content $f | Where-Object { $_ -match 'stayed up|FELL|chassis rev G|chassis bottom|highest leg|drop bracket' }) -join ' | ') } else { "$($c[0]): no summary" }
}
