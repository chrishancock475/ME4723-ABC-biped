# run_flat_patch.ps1 - a short flat patch cut into the R 200 sole and tab (2026-12-02): does the controller that holds the curved
# sole still stand, hold on one leg and step? Same settings as run_tab_shift_lean.ps1 (gait Lt3, k_scale 0.75, 1 deg play).
# flat 20 / 30 mm, centred at 0 or 6 mm toward the heel, without and with the robot's sit-back lean (IMU offset 3 deg);
# plus 30 mm at -6 with the tab moved 4 mm to the heel (105-L / 111-B). st = two steps, hd = one-leg hold 6 s.
# Score: score_seq.py fp1_st, score_hold.py fp1_hd. Baselines without a patch: ts1_*_s00 (no lean), tl1_*_s00_imu3.
$common = "'gaitDir','results_bal_Lt3','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'phiRun',struct('deg',-18,'out',4,'fin',0.5),'cmd',[0 0],'jointPlayDeg',1,'hipRollDegNm',30,'addMass',revK_masses()"
$st = ",'tEnd',31,'fwSeq',struct('steps',2,'standS',4,'stopFrac',0.64,'pauseS',1.5,'finS',3,'betweenS',1)"
$hd = ",'tEnd',20,'fwSeq',struct('steps',1,'standS',4,'stopPh',1.7,'pauseS',6,'finS',3,'betweenS',1)"
$c = [ordered]@{}
foreach ($v in @(@(20, 0, 0), @(20, -6, 0), @(30, 0, 0), @(30, -6, 0), @(30, -6, -4))) {
  foreach ($imu in 0, 3) {
    $tag = "f{0}_c{1:00}_t{2}_imu{3}" -f $v[0], [math]::Abs($v[1]), [math]::Abs($v[2]), $imu
    $x = ",'flatMM',$($v[0]),'flatAtMM',$($v[1]),'imuOffDeg',$imu"
    if ($v[2] -ne 0) { $x += ",'tabShiftMM',$($v[2])" }
    $c["st_$tag"] = $common + $st + $x
    $c["hd_$tag"] = $common + $hd + $x
  }
}
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/fp1_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix fp1 -MaxJobs 7 }
"batch fp1 done"
