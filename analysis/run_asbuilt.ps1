# run_asbuilt.ps1 - sims of the robot AS BUILT (printed 100 mm legs 104-C / 105-C, knee servos on the thighs, rev G/J
# chassis, battery 70 mm below the hip), with the firmware's unlock sequence (rest pose -> glide -> balance fade-in).
# Spec: docs/SPEC_floor_balance_and_walk_validation.md (R2-R4, tests M6, C1-C3).
#   -Installed      controller = the tables in the firmware today (short-leg design, results_bz_70, LQR 3.75) -> test M6
#   (default)       controller designed on the as-built model: -Gait <dir> and one run per -LqrIn value
#   -Scale          balance gain(s) k_scale;  -TrueHz real servo speed(s);  -Walk  the standard stand/walk/stop sequence (29 s)
#   -Extra          more sim options, e.g. ",'mu',0.3";  -Design  more options for the LQR design only, e.g. "'lqrPitchDeg',5"
# One MATLAB per run, in parallel. Results: results_physics/<Prefix>_<...>/physics_summary.txt, trace.csv, png.
param([switch]$Installed, [double[]]$Scale = @(1.0), [double[]]$LqrIn = @(3.75), [double[]]$TrueHz = @(7), [string]$Gait = "results_ss24",
      [switch]$Walk, [double]$TEnd = 6, [string]$Extra = "", [string]$Design = "", [string]$Prefix = "ab", [int]$MaxJobs = 10, [switch]$Gif)
$an = $PSScriptRoot
$plant = "'revC',true,'revCLight',true,'revE',true,'revG',true,'battDrop',70,'ctrlHz',200,'pwmHz',50,'quantDeg',0.09,'ctrlMode','none','lqrOn',true,'fwStart',[0.5 1 0.5]"
if (-not $Gif) { $plant += ",'noGif',true" }
if ($Walk) { $plant += ",'cmd',[0 0;4 1;12 0;18 1;25 0],'tEnd',31" } else { $plant += ",'cmd',[0 0],'tEnd',$TEnd" }
$short = "struct('legScale',0.75,'kneeAtHip',true,'thighMass',0.013,'shinMass',0.0225,'gaitDir','results_bz_70','lqrInDeg',3.75)"
$num = { param($x, $f) ($x.ToString($f, [cultureinfo]::InvariantCulture)) -replace '\.', '' }
$jobs = @(); $tags = @()
foreach ($h in $TrueHz) { foreach ($k in $Scale) { foreach ($li in $LqrIn) {
  if ($Installed) { $tag = "$($Prefix)_inst_w$(& $num $h '0.0')_k$(& $num $k '0.00')"; $ctl = "'ctrlFrom',$short" }
  else {
    $tag = "$($Prefix)_$($Gait -replace '^results_','')_l$(& $num $li '0.00')_w$(& $num $h '0.0')_k$(& $num $k '0.00')"
    $ctl = "'gaitDir','$Gait','lqrInDeg',$li"; if ($Design) { $ctl += ",$Design" }
  }
  if ($tags -contains $tag) { continue }
  $tags += $tag
  while (@(Get-Job -State Running).Count -ge $MaxJobs) { Start-Sleep 3 }
  $call = "physics_tipover_sim('startstop', struct($plant,$ctl,'servoWnTrue',2*pi*$h,'lqrScale',$k$Extra,'tag','$tag'))"
  $jobs += Start-Job -ArgumentList $an, $call, $tag -ScriptBlock { param($an, $call, $tag) Set-Location $an; matlab -sd $an -batch $call *> "$an\results_physics\$($tag)_console.txt" }
} } }
$jobs | Wait-Job | Out-Null; $jobs | Remove-Job
foreach ($t in $tags) {
  $f = "$an\results_physics\$t\physics_summary.txt"
  if (Test-Path $f) { "$($t): " + ((Get-Content $f | Where-Object { $_ -match 'stayed up|FELL|FIRMWARE FALL|fall limits|slowest pole' } | ForEach-Object { $_.Trim() }) -join ' | ') }
  else { "$($t): no summary (see results_physics\$($t)_console.txt)" }
}
