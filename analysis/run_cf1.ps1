# run_cf1.ps1 - THE CHASSIS ROTATION IN THE CARRY (2026-12-03; user: "Yes, sim it").
# On the robot the chassis does not follow the planned rotation (-18 deg, in over the carry): the standing leg takes the
# turn and the contact runs off the front of the tab (5 forward falls on the offset shins; a hold halted before the
# rotation starts held). Here: gait Bd48 on the offset tab (tabShiftMM -4), the rotation scaled (phiRun.scale 1 / 0.5 /
# 0.25 / 0) and with / without the balance taking it as its pitch reference (phiRun.ref 1 / 0).
# Tests: hd = lift, hold 6 s at 1.74 s into the step (where the robot runs halt), foot down;  st = two steps.
# Cases: nom, pl3 (3 deg play in every joint: the case whose lift looks like the robot's).
# Settings otherwise as run_sl1.ps1. Score: score_hold.py cf1_hd, score_seq.py cf1_st --step 48 --tab -26.9,14.7, lift_throw.py cf1.
$common = "'gaitDir','results_bal_Bd48','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'cmd',[0 0],'jointPlayDeg',1,'hipRollDegNm',30,'addMass',revK_masses(),'tabShiftMM',-4"
$phi = [ordered]@{ s100r1 = "'scale',1,'ref',1"; s100r0 = "'scale',1,'ref',0"; s50r1 = "'scale',0.5,'ref',1"; s50r0 = "'scale',0.5,'ref',0"; s25r0 = "'scale',0.25,'ref',0"; s0 = "'scale',0,'ref',0" }
$err = [ordered]@{ nom = ""; pl3 = ",'jointPlayDeg',3" }
$test = [ordered]@{
  hd = ",'tEnd',22,'fwSeq',struct('steps',1,'standS',4,'stopPh',1.74,'pauseS',6,'finS',3,'betweenS',1)"
  st = ",'tEnd',32,'fwSeq',struct('steps',2,'standS',4,'stopFrac',0.64,'pauseS',1.5,'finS',3,'betweenS',1)"
}
$c = [ordered]@{}
foreach ($t in $test.Keys) { foreach ($p in $phi.Keys) { foreach ($e in $err.Keys) {
  $c["${t}_${p}_t4_$e"] = $common + ",'phiRun',struct('deg',-18,'out',4,'fin',0,$($phi[$p]))" + $test[$t] + $err[$e]
} } }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/cf1_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix cf1 -MaxJobs 10 }
"batch cf1 done"
