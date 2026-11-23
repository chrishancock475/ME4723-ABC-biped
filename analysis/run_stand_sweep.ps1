# run_stand_sweep.ps1 - standing-pose sweep (physics_tipover_sim 'standpose'), one MATLAB per pose, in parallel.
#   -Poses "lh:lk:rh:rk,..." team joint angles [deg];  -Prefix tag prefix;  -Short for the sim-only short legs
# Results: results_physics/<Prefix>_<pose>/standpose.csv and physics_summary.txt
param([string[]]$Poses = @('6:0:-6:0'), [string]$Prefix = 'stand', [switch]$Short, [int]$MaxJobs = 12)
$an = $PSScriptRoot
$common = "'revC',true,'revCLight',true,'revE',true,'revG',true,'battDrop',70"
if ($Short) { $common += ",'legScale',0.75,'kneeAtHip',true,'thighMass',0.013,'shinMass',0.0225,'gaitDir','results_bz_70'" }
$jobs = @(); $tags = @()
foreach ($p in $Poses) {
  $q = $p.Split(':'); $tag = "$($Prefix)_" + (($q | ForEach-Object { $_ -replace '-', 'm' -replace '\.', 'p' }) -join '_'); $tags += $tag
  while (@(Get-Job -State Running).Count -ge $MaxJobs) { Start-Sleep 5 }
  $call = "physics_tipover_sim('standpose', struct($common,'tag','$tag','poses',[$($q -join ' ')]))"
  $jobs += Start-Job -ArgumentList $an, $call, $tag -ScriptBlock { param($an, $call, $tag) Set-Location $an; matlab -sd $an -batch $call *> "$an\results_physics\$($tag)_console.txt" }
}
$jobs | Wait-Job | Out-Null; $jobs | Remove-Job
foreach ($t in $tags) { $f = "$an\results_physics\$t\physics_summary.txt"; if (Test-Path $f) { (Get-Content $f | Where-Object { $_ -match '^pose q' }) } else { "$($t): no summary" } }
