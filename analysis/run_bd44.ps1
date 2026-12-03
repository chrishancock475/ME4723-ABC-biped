# run_bd44.ps1 - the shorter-step gaits Bd44 / Bd46 (2026-12-02): as Lt3 with the step cut from 51 to 44 / 46 mm, so that the
# standing foot's contact is 7 / 5 mm inside the rear end of its tab at the lift (Lt3: -0.1 mm). Same sim settings as the
# robot's working hold (k_scale 0.75, 1 deg play, hips 30 deg/N m, phi_fin 0), upright and with the robot's 3 deg sit-back.
# hd = one-leg hold 6 s then the foot set down; st = two steps. Baseline Lt3: cl1_hd_base, cl1_st_base (3 deg), ts1 / tl1.
# Score: score_hold.py bd1_hd, score_seq.py bd1_st.
$st = ",'tEnd',31,'fwSeq',struct('steps',2,'standS',4,'stopFrac',0.64,'pauseS',1.5,'finS',3,'betweenS',1)"
$hd = ",'tEnd',22,'fwSeq',struct('steps',1,'standS',4,'stopPh',1.7,'pauseS',6,'finS',3,'betweenS',1)"
$c = [ordered]@{}
foreach ($g in 'Bd44', 'Bd46') {
  $common = "'gaitDir','results_bal_$g','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'phiRun',struct('deg',-18,'out',4,'fin',0),'cmd',[0 0],'jointPlayDeg',1,'hipRollDegNm',30,'addMass',revK_masses()"
  foreach ($imu in 0, 3) {
    $c["hd_${g}_imu$imu"] = $common + $hd + ",'imuOffDeg',$imu"
    $c["st_${g}_imu$imu"] = $common + $st + ",'imuOffDeg',$imu"
  }
}
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/bd1_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix bd1 -MaxJobs 7 }
"batch bd1 done"
