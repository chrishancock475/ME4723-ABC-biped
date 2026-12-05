# run_sr1.ps1 - SOLE RADIUS SWEEP (2026-12-05; user: "run sims and sweep feet geometry, see if they perform any better than
# the current build"). The current build as in batch cf2 (Bd48, offset tab -4 mm, 1 deg joint play, rev K masses, hips
# 15 deg per N m sideways = the robot's one-leg lean), with the sole and tab re-curved to soleR (new sim option; the arc
# positions of the tab ends are kept, the LQR table is redesigned in the sim for each foot). 200 = the printed foot.
# Tests as cf2: hd = one-leg hold at 1.74 s, st = two steps; for the robot's full chassis rotation (s100r1) and half (s50r1).
# Score: score_hold.py sr1_hd ; score_seq.py sr1_st --step 48 --tab -26.9,14.7 ; leg check on the st runs.
param([int]$MaxJobs = 12, [string]$Only = "")
$common = "'gaitDir','results_bal_Bd48','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'cmd',[0 0],'jointPlayDeg',1,'addMass',revK_masses(),'tabShiftMM',-4,'hipRollDegNm',15"
$phi = [ordered]@{ s100r1 = "'scale',1,'ref',1"; s50r1 = "'scale',0.5,'ref',1" }
$test = [ordered]@{
  hd = ",'tEnd',22,'fwSeq',struct('steps',1,'standS',4,'stopPh',1.74,'pauseS',6,'finS',3,'betweenS',1)"
  st = ",'tEnd',32,'fwSeq',struct('steps',2,'standS',4,'stopFrac',0.64,'pauseS',1.5,'finS',3,'betweenS',1)"
}
$c = [ordered]@{}
foreach ($t in $test.Keys) { foreach ($p in $phi.Keys) { foreach ($r in 150, 175, 200, 225, 250, 300) {
  $c["${t}_${p}_R${r}"] = $common + ",'soleR',$r,'phiRun',struct('deg',-18,'out',4,'fin',0,$($phi[$p]))" + $test[$t]
} } }
if ($Only) { foreach ($k in @($c.Keys)) { if ($k -notlike $Only) { $c.Remove($k) } } }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/sr1_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix sr1 -MaxJobs $MaxJobs }
"batch sr1 done"
