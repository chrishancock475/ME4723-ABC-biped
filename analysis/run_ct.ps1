# run_ct.ps1 - the chassis tilt as the balancer (firmware ct, sim option ctFb), 2026-12-02: the chassis turns on both hips, legs
# kept to the floor, until the standing foot's contact is at the target. Gait Bd48 (48 mm), settings of the robot's runs.
# The sim stands 10 to 20 mm further toward the toe than the robot, so each case is run upright and with the 3 / 5 deg sit-back.
# hd = one-leg hold 6 s + foot down; st = two steps. Score: score_hold.py ct1_hd, score_seq.py ct1_st.
$st = ",'tEnd',31,'fwSeq',struct('steps',2,'standS',6,'stopFrac',0.64,'pauseS',1.5,'finS',3,'betweenS',1)"
$hd = ",'tEnd',24,'fwSeq',struct('steps',1,'standS',6,'stopPh',1.74,'pauseS',6,'finS',3,'betweenS',1)"
$common = "'gaitDir','results_bal_Bd48','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'phiRun',struct('deg',-18,'out',4,'fin',0),'cmd',[0 0],'jointPlayDeg',1,'hipRollDegNm',30,'addMass',revK_masses()"
$v = [ordered]@{
  off  = ""
  t15  = ",'ctFb',struct('T',1.5,'ref',-2,'ref2',-17.3,'maxDeg',12)"
  t3   = ",'ctFb',struct('T',3,'ref',-2,'ref2',-17.3,'maxDeg',12)"
  t05  = ",'ctFb',struct('T',0.5,'ref',-2,'ref2',-17.3,'maxDeg',12)"
}
$c = [ordered]@{}
foreach ($k in $v.Keys) { foreach ($imu in 0, 3, 5) { $c["hd_${k}_imu$imu"] = $common + $hd + ",'imuOffDeg',$imu" + $v[$k] } }
foreach ($k in 'off', 't15') { foreach ($imu in 0, 3) { $c["st_${k}_imu$imu"] = $common + $st + ",'imuOffDeg',$imu" + $v[$k] } }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/ct1_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix ct1 -MaxJobs 7 }
"batch ct1 done"
