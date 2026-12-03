# run_cc_ld.ps1 - the firmware's two new loops in the simulation (2026-12-02): contact centring (ccFb) and the rocking damper
# (ldFb), on the settings of the robot's working hold (gait Lt3, k_scale 0.75, 1 deg play, hips 30 deg/N m, lean 3 deg back
# as the robot sits). hd = one-leg hold 6 s and the foot set down; st = two steps. Score: score_hold.py cl1_hd, score_seq.py cl1_st.
$common = "'gaitDir','results_bal_Lt3','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'phiRun',struct('deg',-18,'out',4,'fin',0),'cmd',[0 0],'jointPlayDeg',1,'hipRollDegNm',30,'addMass',revK_masses(),'imuOffDeg',3"
$hd = ",'tEnd',22,'fwSeq',struct('steps',1,'standS',4,'stopPh',1.7,'pauseS',6,'finS',3,'betweenS',1)"
$st = ",'tEnd',31,'fwSeq',struct('steps',2,'standS',4,'stopFrac',0.64,'pauseS',1.5,'finS',3,'betweenS',1)"
$v = [ordered]@{
  base   = ""
  ld03   = ",'ldFb',struct('k',0.3,'tau',0.3,'maxDeg',8)"
  ld06   = ",'ldFb',struct('k',0.6,'tau',0.3,'maxDeg',8)"
  ld10   = ",'ldFb',struct('k',1.0,'tau',0.3,'maxDeg',8)"
  ccds03 = ",'ccFb',struct('T',0.3,'ref',-2,'maxDeg',6,'ds',true,'ref2',-15)"
  ccds3  = ",'ccFb',struct('T',3,'ref',-2,'maxDeg',6,'ds',true,'ref2',-15)"
  cc1    = ",'ccFb',struct('T',1,'ref',-2,'maxDeg',6,'ds',false,'ref2',-15)"
  cc3    = ",'ccFb',struct('T',3,'ref',-2,'maxDeg',6,'ds',false,'ref2',-15)"
  cc3ld06 = ",'ccFb',struct('T',3,'ref',-2,'maxDeg',6,'ds',false,'ref2',-15),'ldFb',struct('k',0.6,'tau',0.3,'maxDeg',8)"
}
$c = [ordered]@{}
foreach ($k in $v.Keys) { $c["hd_$k"] = $common + $hd + $v[$k] }
foreach ($k in 'base', 'ld06', 'cc3', 'cc3ld06') { $c["st_$k"] = $common + $st + $v[$k] }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/cl1_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix cl1 -MaxJobs 7 }
"batch cl1 done"
