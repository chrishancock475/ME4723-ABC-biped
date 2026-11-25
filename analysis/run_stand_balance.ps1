# run_stand_balance.ps1 - standing with the LQR balance on: true servo bandwidth x gain scale (k_scale), robot timing.
# Reproduces / fixes the 2026-11-25 hardware result (falls within 1-2 s unsupported at k_scale 0.5..1).
param([double[]]$TrueHz = @(4.5, 6, 8, 10, 14), [double[]]$Scale = @(0.5, 1.0), [string]$Extra = "", [string]$Prefix = "sb",
      [double]$TEnd = 6, [int]$MaxJobs = 10, [double]$LqrIn = 3.75)
$an = $PSScriptRoot
$common = "'legScale',0.75,'kneeAtHip',true,'thighMass',0.013,'shinMass',0.0225,'revC',true,'revCLight',true,'revE',true,'revG',true,'ctrlHz',200,'pwmHz',50,'quantDeg',0.09,'ctrlMode','none','lqrOn',true,'lqrInDeg',$LqrIn,'battDrop',70,'gaitDir','results_bz_70','cmd',[0 0],'tEnd',$TEnd,'noGif',true$Extra"
$jobs = @(); $tags = @()
foreach ($h in $TrueHz) { foreach ($k in $Scale) {
  $tag = "$($Prefix)_w$(($h.ToString('0.0')) -replace '\.','')_k$(($k.ToString('0.00')) -replace '\.','')"
  $tags += $tag
  while (@(Get-Job -State Running).Count -ge $MaxJobs) { Start-Sleep 3 }
  $call = "physics_tipover_sim('startstop', struct($common,'servoWnTrue',2*pi*$h,'lqrScale',$k,'tag','$tag'))"
  $jobs += Start-Job -ArgumentList $an, $call, $tag -ScriptBlock { param($an, $call, $tag) Set-Location $an; matlab -sd $an -batch $call *> "$an\results_physics\$($tag)_console.txt" }
} }
$jobs | Wait-Job | Out-Null; $jobs | Remove-Job
foreach ($t in $tags) {
  $f = "$an\results_physics\$t\physics_summary.txt"
  if (Test-Path $f) { "$($t): " + ((Get-Content $f | Where-Object { $_ -match 'stayed up|FELL|fell|max tilt|tilt' } | Select-Object -First 3) -join ' | ') } else { "$($t): no summary" }
}
