# run_sl1.ps1 - CAN THE PLAN "OFFSET SHINS + SLOWER LIFT + STEP, SETTLE, STEP" BE SHOWN IN THE SIM? (2026-12-03;
# user: "sim whatever you need to verify this").
# Gaits: Bd48 (lift 0.78 s), Bd48L15 (lift 1.5 s), Bd48L22 (lift 2.2 s). Tab as built (t0) or 4 mm to the heel (t4 = 105-L / 111-B).
# Tests: hd = lift, hold 6 s on one leg in mid carry, foot down;  st = two steps;  ms = six steps with 6 s standing between.
# Error cases: nom, kn (both knees 2 deg back), imu3 (3 deg sit-back), pl3 (3 deg play in every joint).
# Settings otherwise as run_bd48.ps1 (batch be1); the Bd48 nom and imu3 runs are repeated here so every comparison is in one batch.
# Score: score_hold.py sl1_hd, score_seq.py sl1_st --step 48, score_seq.py sl1_ms --step 48 (t4 runs: --tab -26.9,14.7).
$common = "'lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'phiRun',struct('deg',-18,'out',4,'fin',0),'cmd',[0 0],'jointPlayDeg',1,'hipRollDegNm',30,'addMass',revK_masses()"
$g = [ordered]@{ B = @('results_bal_Bd48', 1.7, 0.0); L15 = @('results_bal_Bd48L15', 2.45, 0.72); L22 = @('results_bal_Bd48L22', 3.15, 1.42) }   # folder, mid-carry time, extra step time
$err = [ordered]@{ nom = ""; kn = ",'zeroErrDeg',[0 -2 0 -2]"; imu3 = ",'imuOffDeg',3"; pl3 = ",'jointPlayDeg',3" }
$c = [ordered]@{}
function Add-Case($name, $gk, $ts, $ek, $test) {
  $gd = $g[$gk]; $x = ""; if ($ts -ne 0) { $x = ",'tabShiftMM',-$ts" }
  $inv = [cultureinfo]::InvariantCulture
  switch ($test) {
    'hd' { $te = (22 + $gd[2]).ToString($inv); $s = ",'tEnd',$te,'fwSeq',struct('steps',1,'standS',4,'stopPh',$($gd[1].ToString($inv)),'pauseS',6,'finS',3,'betweenS',1)" }
    'st' { $te = (31 + 2 * $gd[2] + 1).ToString($inv); $s = ",'tEnd',$te,'fwSeq',struct('steps',2,'standS',4,'stopFrac',0.64,'pauseS',1.5,'finS',3,'betweenS',1)" }
    'ms' { $te = (96 + 6 * $gd[2]).ToString($inv); $s = ",'tEnd',$te,'fwSeq',struct('steps',6,'standS',4,'stopFrac',0.64,'pauseS',1.5,'finS',3,'betweenS',6)" }
  }
  $script:c["${test}_${gk}_t${ts}_$ek"] = "'gaitDir','$($gd[0])'," + $common + $s + $err[$ek] + $x
}
foreach ($test in 'hd', 'st') {
  foreach ($gk in $g.Keys) { foreach ($ts in 0, 4) { Add-Case "" $gk $ts 'nom' $test } }                       # 12: every gait, both tabs
  foreach ($gk in 'B', 'L15') { foreach ($ts in 0, 4) { foreach ($ek in 'kn', 'imu3', 'pl3') { Add-Case "" $gk $ts $ek $test } } }   # 24: error cases
}
foreach ($gk in 'B', 'L15') { foreach ($ts in 0, 4) { Add-Case "" $gk $ts 'nom' 'ms' } }                        # 4: six steps
foreach ($gk in 'B', 'L15') { Add-Case "" $gk 4 'kn' 'ms'; Add-Case "" $gk 4 'pl3' 'ms' }                       # 4: six steps with errors
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/sl1_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix sl1 -MaxJobs 10 }
"batch sl1 done"
