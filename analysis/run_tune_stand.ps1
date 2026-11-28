# run_tune_stand.ps1 - controller tuning runs for STANDING on the robot as it is (2026-11-27).
# Model: as built (100 mm legs), gait results_light, rate filter 8 Hz + notch 28 Hz, true servos 7 Hz, sideways give at
# the hips 47 deg per N m, gyro noise 0.25 deg/s, firmware unlock sequence. One 9 s run per case: unlock at 0.5 s, a push
# of -Push N for 0.1 s at 5.0 s. Score the runs with score_stand.py.
#   -Cases   hashtable  tag -> extra sim options (a string such as "'lqrInDeg',1,'lqrArcMM',10")
#   -Push    push force [N], + forward (default 0.35); -Prefix folder prefix; -Extra options added to every case
param([Parameter(Mandatory = $true)][System.Collections.IDictionary]$Cases, [double]$Push = 0.35, [string]$Prefix = "t1", [string]$Extra = "", [int]$MaxJobs = 9)
$an = $PSScriptRoot
$f = $Push.ToString([cultureinfo]::InvariantCulture)
$base = "'revC',true,'revCLight',true,'revE',true,'revG',true,'battDrop',70,'ctrlHz',200,'pwmHz',50,'quantDeg',0.09,'ctrlMode','none','lqrOn',true,'noGif',true,'cmd',[0 0],'servoWnTrue',2*pi*7,'fwStart',[0.5 1 0.5],'tEnd',9,'gaitDir','results_light','lqrInDeg',2,'rateLpHz',8,'rateNotchHz',28,'rateNotchQ',2.5,'hipRollDegNm',47,'gyroNoiseDps',0.25,'push',struct('t',5.0,'tau',0,'F',[0;0;$f],'dur',0.1)"
$jobs = @(); $tags = @()
foreach ($k in $Cases.Keys) {
  $tag = "$($Prefix)_$k"; $tags += $tag
  while (@(Get-Job -State Running).Count -ge $MaxJobs) { Start-Sleep 3 }
  # later options win in struct(): a case can override anything in the base
  $call = "physics_tipover_sim('startstop', tuneOpts({$base}, {$($Cases[$k])$Extra}, '$tag'))"
  $jobs += Start-Job -ArgumentList $an, $call, $tag -ScriptBlock { param($an, $call, $tag) Set-Location $an; matlab -sd $an -batch $call *> "$an\results_physics\$($tag)_console.txt" }
}
$jobs | Wait-Job | Out-Null; $jobs | Remove-Job
foreach ($t in $tags) {
  $s = "$an\results_physics\$t\physics_summary.txt"
  if (Test-Path $s) { "$($t): " + ((Get-Content $s | Where-Object { $_ -match 'stayed up|FELL|slowest pole' } | ForEach-Object { $_.Trim() }) -join ' | ') }
  else { "$($t): no summary: " + ((Get-Content "$an\results_physics\$($t)_console.txt" -Tail 4) -join ' / ') }
}
