# run_ct3.ps1 - chassis-tilt balancer, gains redone from the sim's own response (2.2 mm of contact per degree of tilt, not 0.8): integral 0.45 deg per mm / T, ct_d 0.03 / 0.06 and the opposite sign. 2026-12-03. As run_ct.ps1, upright only (the sit-back
# emulation biases the IMU, which this loop reads: not a fair case). Score: score_hold.py ct2_hd, score_seq.py ct2_st.
$st = ",'tEnd',31,'fwSeq',struct('steps',2,'standS',6,'stopFrac',0.64,'pauseS',1.5,'finS',3,'betweenS',1)"
$hd = ",'tEnd',24,'fwSeq',struct('steps',1,'standS',6,'stopPh',1.74,'pauseS',6,'finS',3,'betweenS',1)"
$common = "'gaitDir','results_bal_Bd48','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'phiRun',struct('deg',-18,'out',4,'fin',0),'cmd',[0 0],'jointPlayDeg',1,'hipRollDegNm',30,'addMass',revK_masses(),'imuOffDeg',0"
$v = [ordered]@{
  t15d00 = ",'ctFb',struct('T',1.5,'ref',-2,'ref2',-17.3,'maxDeg',12,'d',0)"
  t15d003 = ",'ctFb',struct('T',1.5,'ref',-2,'ref2',-17.3,'maxDeg',12,'d',0.03)"
  t15d006 = ",'ctFb',struct('T',1.5,'ref',-2,'ref2',-17.3,'maxDeg',12,'d',0.06)"
  t3d00  = ",'ctFb',struct('T',3,'ref',-2,'ref2',-17.3,'maxDeg',12,'d',0)"
  t3d003 = ",'ctFb',struct('T',3,'ref',-2,'ref2',-17.3,'maxDeg',12,'d',0.03)"
  t99d003 = ",'ctFb',struct('T',99,'ref',-2,'ref2',-17.3,'maxDeg',12,'d',0.03)"
  t99dm003 = ",'ctFb',struct('T',99,'ref',-2,'ref2',-17.3,'maxDeg',12,'d',-0.03)"
}
$c = [ordered]@{}
foreach ($k in $v.Keys) { $c["hd_$k"] = $common + $hd + $v[$k] }
foreach ($k in @()) { $c["st_$k"] = $common + $st + $v[$k] }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/ct3_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix ct3 -MaxJobs 8 }
"batch ct3 done"
