# run_tune_walk.ps1 - walking runs on the robot as it is (2026-11-27), for gait and controller tuning.
# Model: as built (100 mm legs), rate filter 8 Hz + notch 28 Hz, true servos 7 Hz, sideways give at the hips
# 47 deg per N m, gyro noise 0.25 deg/s, firmware unlock sequence. Sequence: stand, walk from 3 s for -WalkS seconds,
# stop, stand until the end. Score the runs with score_walk.py.
#   -Cases   hashtable  tag -> extra sim options (a string such as "'gaitDir','results_light','lqrInDeg',2")
#   -WalkS   seconds of walking (default 8 = 2.5 gait cycles of 3.2 s); -Prefix folder prefix; -Extra options for every case
param([Parameter(Mandatory = $true)][System.Collections.IDictionary]$Cases, [double]$WalkS = 8, [string]$Prefix = "w1", [string]$Extra = "", [int]$MaxJobs = 9)
$an = $PSScriptRoot
$t1 = (3 + $WalkS).ToString([cultureinfo]::InvariantCulture); $te = (3 + $WalkS + 5).ToString([cultureinfo]::InvariantCulture)
$base = "'revC',true,'revCLight',true,'revE',true,'revG',true,'battDrop',70,'ctrlHz',200,'pwmHz',50,'quantDeg',0.09,'ctrlMode','none','lqrOn',true,'noGif',true,'cmd',[0 0;3 1;$t1 0],'tEnd',$te,'servoWnTrue',2*pi*7,'fwStart',[0.5 1 0.5],'gaitDir','results_light','lqrInDeg',2,'rateLpHz',8,'rateNotchHz',28,'rateNotchQ',2.5,'hipRollDegNm',47,'gyroNoiseDps',0.25"
$jobs = @(); $tags = @()
foreach ($k in $Cases.Keys) {
  $tag = "$($Prefix)_$k"; $tags += $tag
  while (@(Get-Job -State Running).Count -ge $MaxJobs) { Start-Sleep 3 }
  $call = "physics_tipover_sim('startstop', tuneOpts({$base}, {$($Cases[$k])$Extra}, '$tag'))"
  $jobs += Start-Job -ArgumentList $an, $call, $tag -ScriptBlock { param($an, $call, $tag) Set-Location $an; matlab -sd $an -batch $call *> "$an\results_physics\$($tag)_console.txt" }
}
$jobs | Wait-Job | Out-Null; $jobs | Remove-Job
foreach ($t in $tags) {
  $s = "$an\results_physics\$t\physics_summary.txt"
  if (-not (Test-Path $s)) { "$($t): no summary: " + ((Get-Content "$an\results_physics\$($t)_console.txt" -Tail 4) -join ' / ') }
}
