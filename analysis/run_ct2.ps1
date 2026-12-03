# run_ct2.ps1 - chassis-tilt balancer with the damping term (ct_d), 2026-12-03. As run_ct.ps1, upright only (the sit-back
# emulation biases the IMU, which this loop reads: not a fair case). Score: score_hold.py ct2_hd, score_seq.py ct2_st.
$st = ",'tEnd',31,'fwSeq',struct('steps',2,'standS',6,'stopFrac',0.64,'pauseS',1.5,'finS',3,'betweenS',1)"
$hd = ",'tEnd',24,'fwSeq',struct('steps',1,'standS',6,'stopPh',1.74,'pauseS',6,'finS',3,'betweenS',1)"
$common = "'gaitDir','results_bal_Bd48','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'phiRun',struct('deg',-18,'out',4,'fin',0),'cmd',[0 0],'jointPlayDeg',1,'hipRollDegNm',30,'addMass',revK_masses(),'imuOffDeg',0"
$v = [ordered]@{
  t15d01 = ",'ctFb',struct('T',1.5,'ref',-2,'ref2',-17.3,'maxDeg',12,'d',0.1)"
  t15d02 = ",'ctFb',struct('T',1.5,'ref',-2,'ref2',-17.3,'maxDeg',12,'d',0.2)"
  t15d04 = ",'ctFb',struct('T',1.5,'ref',-2,'ref2',-17.3,'maxDeg',12,'d',0.4)"
  t3d02  = ",'ctFb',struct('T',3,'ref',-2,'ref2',-17.3,'maxDeg',12,'d',0.2)"
  t05d02 = ",'ctFb',struct('T',0.5,'ref',-2,'ref2',-17.3,'maxDeg',12,'d',0.2)"
  t99d02 = ",'ctFb',struct('T',99,'ref',-2,'ref2',-17.3,'maxDeg',12,'d',0.2)"
}
$c = [ordered]@{}
foreach ($k in $v.Keys) { $c["hd_$k"] = $common + $hd + $v[$k] }
foreach ($k in 't15d02', 't3d02') { $c["st_$k"] = $common + $st + $v[$k] }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/ct2_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix ct2 -MaxJobs 8 }
"batch ct2 done"
