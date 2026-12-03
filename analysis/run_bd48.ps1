# run_bd48.ps1 - 48 mm step (gait Bd48) on the tab as built and on the tab moved 4 mm to the heel (105-L / 111-B), 2026-12-02.
# Lift margin + fore-aft gap between the two tabs is fixed by the tab's FRONT end: about 9.5 mm with the tab as built
# (44 mm: 7.1 + 2.4, 51 mm: -0.1 + 9.4). The tab moved 4 mm back gives 4 mm more of it: 48 mm step = 6.5 mm margin + 6.4 mm gap.
# Settings as run_bd44.ps1. Score: score_hold.py be1_hd, score_seq.py be1_st.
$st = ",'tEnd',31,'fwSeq',struct('steps',2,'standS',4,'stopFrac',0.64,'pauseS',1.5,'finS',3,'betweenS',1)"
$hd = ",'tEnd',22,'fwSeq',struct('steps',1,'standS',4,'stopPh',1.7,'pauseS',6,'finS',3,'betweenS',1)"
$common = "'gaitDir','results_bal_Bd48','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'phiRun',struct('deg',-18,'out',4,'fin',0),'cmd',[0 0],'jointPlayDeg',1,'hipRollDegNm',30,'addMass',revK_masses()"
$c = [ordered]@{}
foreach ($ts in 0, 4) {
  $x = ""; if ($ts -ne 0) { $x = ",'tabShiftMM',-$ts" }
  foreach ($imu in 0, 3) {
    $c["hd_t${ts}_imu$imu"] = $common + $hd + ",'imuOffDeg',$imu" + $x
    $c["st_t${ts}_imu$imu"] = $common + $st + ",'imuOffDeg',$imu" + $x
  }
}
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/be1_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix be1 -MaxJobs 7 }
"batch be1 done"
