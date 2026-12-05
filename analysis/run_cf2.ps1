# run_cf2.ps1 - HOW STIFF ARE THE HIPS SIDEWAYS, AND DOES HALF THE CHASSIS ROTATION THEN CLEAR THE LEGS? (2026-12-03; user:
# "No, keep working in sim"). In batch cf1 (hipRollDegNm 30) the sim leans -7.1 deg on one leg; the robot's recordings of
# 2026-12-03 show -3.9 to -5.2. Here the sideways give is 20 / 15 / 10 deg per N m, for the robot's present setting
# (phiRun scale 1, ref 1) and for half the rotation (scale 0.5, ref 1). Bd48, offset tab, nominal joints (1 deg play).
# Tests as run_cf1.ps1: hd = hold at 1.74 s, st = two steps. Read: one-leg roll of the hd runs against the robot's, then
# score_seq.py cf2_st --step 48 --tab -26.9,14.7 (leg-contact check) at the give that matches.
$common = "'gaitDir','results_bal_Bd48','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'cmd',[0 0],'jointPlayDeg',1,'addMass',revK_masses(),'tabShiftMM',-4"
$phi = [ordered]@{ s100r1 = "'scale',1,'ref',1"; s50r1 = "'scale',0.5,'ref',1" }
$test = [ordered]@{
  hd = ",'tEnd',22,'fwSeq',struct('steps',1,'standS',4,'stopPh',1.74,'pauseS',6,'finS',3,'betweenS',1)"
  st = ",'tEnd',32,'fwSeq',struct('steps',2,'standS',4,'stopFrac',0.64,'pauseS',1.5,'finS',3,'betweenS',1)"
}
$c = [ordered]@{}
foreach ($t in $test.Keys) { foreach ($p in $phi.Keys) { foreach ($h in 20, 15, 10) {
  $c["${t}_${p}_h${h}_t4_nom"] = $common + ",'hipRollDegNm',$h,'phiRun',struct('deg',-18,'out',4,'fin',0,$($phi[$p]))" + $test[$t]
} } }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/cf2_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix cf2 -MaxJobs 12 }
"batch cf2 done"
