# run_ov1.ps1 - OVERNIGHT 2026-12-06 (user: "run more simulations and identify how you can make the walking more stable and
# faster"). The robot's working walk of 2026-12-05 in the sim, four steps: Bd48, balance x0.75, a QUARTER of the chassis
# rotation with half of it kept in the finish (sq_phl / sq_phr 0.25, phi_fin 0.5), stop at 3.38 s into the step (stop_ph),
# balance there pauseS, finish move finS. Build as batch cf2 / sr1 (offset tab -4 mm, 1 deg play, rev K masses, hips 15 deg/N m).
# The sim has no contact hold: the settle between steps is a plain 2 s stand (betweenS).
#   A  the robot's times (pause 4, finish 3) against servo zero errors and build variation: does the sim show what the robot
#      showed (right knee 1 to 2 deg off = falls in the right carry)?
#   B  shorter landing wait and finish move, each nominal and with right knee -1 / +1 deg and 2 deg of play.
# Score: score_seq.py ov1 --step 48 --tab -26.9,14.7 (the leg check runs on its PASS runs).
param([int]$MaxJobs = 14, [string]$Only = "")
$common = "'gaitDir','results_bal_Bd48','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'cmd',[0 0],'addMass',revK_masses(),'tabShiftMM',-4,'phiRun',struct('deg',-18,'out',4,'fin',0.5,'scale',0.25,'ref',1)"
$var = [ordered]@{
  nom  = "'jointPlayDeg',1,'hipRollDegNm',15"
  kRm1 = "'jointPlayDeg',1,'hipRollDegNm',15,'zeroErrDeg',[0 0 0 -1]"
  kRp1 = "'jointPlayDeg',1,'hipRollDegNm',15,'zeroErrDeg',[0 0 0 1]"
  kRm2 = "'jointPlayDeg',1,'hipRollDegNm',15,'zeroErrDeg',[0 0 0 -2]"
  kRp2 = "'jointPlayDeg',1,'hipRollDegNm',15,'zeroErrDeg',[0 0 0 2]"
  kLm2 = "'jointPlayDeg',1,'hipRollDegNm',15,'zeroErrDeg',[0 -2 0 0]"
  kLp2 = "'jointPlayDeg',1,'hipRollDegNm',15,'zeroErrDeg',[0 2 0 0]"
  pl2  = "'jointPlayDeg',2,'hipRollDegNm',15"
  h20  = "'jointPlayDeg',1,'hipRollDegNm',20"
}
$timing = @(@(4, 3), @(3, 3), @(2, 3), @(1, 3), @(0.5, 3), @(4, 2), @(4, 1.5), @(4, 1), @(2, 2), @(1, 1.5), @(1, 1))
$c = [ordered]@{}
foreach ($tm in $timing) {
  $p = $tm[0]; $f = $tm[1]; $base = ($p -eq 4 -and $f -eq 3)
  foreach ($v in $var.Keys) {
    if (-not $base -and $v -notin @('nom', 'kRm1', 'kRp1', 'pl2')) { continue }
    $tEnd = [Math]::Ceiling(4 + 2 + 4 * (4.3 + $p + $f + 2) + 4)
    $ps = $p.ToString([cultureinfo]::InvariantCulture); $fs = $f.ToString([cultureinfo]::InvariantCulture)
    $c["p$($ps -replace '\.','')f$($fs -replace '\.','')_$v"] = $common + ",$($var[$v]),'tEnd',$tEnd,'fwSeq',struct('steps',4,'standS',4,'stopPh',3.38,'pauseS',$ps,'finS',$fs,'betweenS',2)"
  }
}
if ($Only) { foreach ($k in @($c.Keys)) { if ($k -notlike $Only) { $c.Remove($k) } } }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/ov1_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix ov1 -MaxJobs $MaxJobs }
"batch ov1 done"
