# run_cc2.ps1 - one-leg contact centring with BOTH hips turning (2026-12-03), gait Bd48, the robot's settings; hold 4 s + foot
# down, upright and 3 deg sit-back; and two steps. Score: score_hold.py cc2_hd, score_seq.py cc2_st (leg contact!).
$st = ",'tEnd',31,'fwSeq',struct('steps',2,'standS',6,'stopFrac',0.64,'pauseS',1.5,'finS',3,'betweenS',1)"
$hd = ",'tEnd',24,'fwSeq',struct('steps',1,'standS',6,'stopPh',1.74,'pauseS',4,'finS',3,'betweenS',1)"
$common = "'gaitDir','results_bal_Bd48','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'phiRun',struct('deg',-18,'out',4,'fin',0),'cmd',[0 0],'jointPlayDeg',1,'hipRollDegNm',30,'addMass',revK_masses()"
$cc = ",'ccFb',struct('T',2,'ref',-2,'maxDeg',6,'ds',false,'ref2',-15)"
$c = [ordered]@{}
foreach ($imu in 0, 3) { $c["hd_cc_imu$imu"] = $common + $hd + ",'imuOffDeg',$imu" + $cc; $c["st_cc_imu$imu"] = $common + $st + ",'imuOffDeg',$imu" + $cc; $c["st_off_imu$imu"] = $common + $st + ",'imuOffDeg',$imu" }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/cc2_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix cc2 -MaxJobs 7 }
"batch cc2 done"
