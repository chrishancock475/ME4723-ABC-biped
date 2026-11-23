# run_pid_sweep.ps1 - PID balance retune for rev G on the Motor Carrier (synchronised 50 Hz frames, 1 us pulses).
# Gains are scaled from the PID design (physics_tipover_sim defaults): Kp = KpS * [-0.11205 0.00054],
# Kd = KdS * [-0.1035 0.1883], Ki fixed at [-0.0036 -0.0034] unless -KiS is given.
#   -Grid "KpS:KdS[:KiS],..."   points to run;  -Tests nom,mu03,wn45,wn8,s15,s17;  -Prefix tag prefix
# Results: results_physics/<Prefix>_p<KpS>_d<KdS>[_i<KiS>]_<test>/physics_summary.txt
param([string[]]$Grid = @('0.9:1'), [string]$Prefix = 'rGpid', [string[]]$Tests = @('nom'), [int]$MaxJobs = 12)
$an = $PSScriptRoot
$common = "'legScale',0.75,'kneeAtHip',true,'thighMass',0.013,'shinMass',0.0225,'revC',true,'revCLight',true,'revE',true,'revG',true,'ctrlHz',200,'pwmHz',50,'quantDeg',0.09,'ctrlMode','none','lqrOn',false,'pidOn',true,'battDrop',70,'gaitDir','results_bz_70'"
$tdef = @{ nom = ""; mu03 = ",'mu',0.3"; wn45 = ",'servoWnTrue',2*pi*4.5"; wn8 = ",'servoWnTrue',2*pi*8"; s15 = ",'Tstep',1.5"; s17 = ",'Tstep',1.7" }
$cases = @()
foreach ($g in $Grid) {
  $p = $g.Split(':'); $kp = [double]$p[0]; $kd = [double]$p[1]; $ki = 1.0; if ($p.Count -gt 2) { $ki = [double]$p[2] }
  $gains = ",'pidKp',[{0} {1}],'pidKd',[{2} {3}],'pidKi',[{4} {5}]" -f (-0.11205 * $kp), (0.00054 * $kp), (-0.1035 * $kd), (0.1883 * $kd), (-0.0036 * $ki), (-0.0034 * $ki)
  $name = "$($Prefix)_p$(($kp.ToString('0.00')) -replace '\.','')_d$(($kd.ToString('0.00')) -replace '\.','')"
  if ($p.Count -gt 2) { $name += "_i$(($ki.ToString('0.00')) -replace '\.','')" }
  foreach ($t in $Tests) { $cases += ,@("$($name)_$t", "$gains$($tdef[$t])") }
}
$jobs = @()
foreach ($c in $cases) {
  while (@(Get-Job -State Running).Count -ge $MaxJobs) { Start-Sleep 5 }
  $call = "physics_tipover_sim('startstop', struct($common$($c[1]),'tag','$($c[0])'))"
  $jobs += Start-Job -ArgumentList $an, $call, $c[0] -ScriptBlock { param($an, $call, $tag) Set-Location $an; matlab -sd $an -batch $call *> "$an\results_physics\$($tag)_console.txt" }
}
$jobs | Wait-Job | Out-Null
$jobs | Remove-Job
foreach ($c in $cases) {
  $f = "$an\results_physics\$($c[0])\physics_summary.txt"
  if (Test-Path $f) { "$($c[0]): " + ((((Get-Content $f | Where-Object { $_ -match 'stayed up|FELL' }) -join ' ') -replace '\s+', ' ') -replace '^ ?(stayed up|FELL at t = [\d.]+ s)[^.]*\. Max torso tilt: sideways ([\d.]+) deg, fore-aft ([\d.]+) deg\. Walked (-?\d+) mm, heading drift (-?[\d.]+).*$', '$1 | tilt $2/$3 | $4 mm | drift $5') } else { "$($c[0]): no summary" }
}
