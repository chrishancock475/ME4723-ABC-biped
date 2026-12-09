# run_ls1.ps1 - DOES A SLOWER LEG LIFT SHRINK THE PITCH SWING AFTER THE LIFT? (2026-12-05; user: "Yes, slower lift").
# On the robot the right-leg step falls when the pitch swings several degrees in the first second after the lift and the
# contact runs off the 41.6 mm tab (5 falls and 2 near-misses on 2026-12-05, with and without the chassis rotation).
# Gaits: Bd48 (lift as now), Bd48L15 (lift 1.5 s), Bd48L22 (lift 2.2 s), all from replan_from('Bd48', ..., 'Tlift', x).
# Settings as batch cf2 at the sideways give that matched the robot (15 deg/N m), 1 deg play, offset tab, two steps (st),
# chassis rotation half and a quarter. The sim has held every setting the robot fell with, so read the SIZE of the pitch
# swing after each lift (analysis/lift_swing.py) and the leg-contact check, not pass / fail.
$base = "'lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'cmd',[0 0],'jointPlayDeg',1,'addMass',revK_masses(),'tabShiftMM',-4,'hipRollDegNm',15"
$gait = [ordered]@{ L00 = 'results_bal_Bd48'; L15 = 'results_bal_Bd48L15'; L22 = 'results_bal_Bd48L22' }
$phi = [ordered]@{ s50 = "'scale',0.5,'ref',1"; s25 = "'scale',0.25,'ref',1" }
$c = [ordered]@{}
foreach ($g in $gait.Keys) { foreach ($p in $phi.Keys) {
  $c["st_${g}_${p}"] = "'gaitDir','$($gait[$g])'," + $base + ",'phiRun',struct('deg',-18,'out',4,'fin',0,$($phi[$p])),'tEnd',40,'fwSeq',struct('steps',2,'standS',4,'stopFrac',0.64,'pauseS',1.5,'finS',3,'betweenS',1)"
} }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/ls1_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix ls1 -MaxJobs 6 }
"batch ls1 done"
