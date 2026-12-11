# run_sp1.ps1 - SPEED SWEEP 2026-12-10 (user: "what is the fastest you can get the robot to go in simulations?", then
# "Yes, sweep it"). The robot's working walk (as batch ov1: Bd48, balance x0.75, a quarter of the chassis rotation,
# offset tab -4 mm = rev L, 1 deg play, rev K masses, hips 15 deg/N m), four steps, with
#   gait  Bd48 and the same plan with every phase time x0.80 / 0.65 / 0.50 (Bd48t80 / t65 / t50; replan_from),
#   waits (landing wait pauseS / finish move finS / stand between steps betweenS) 4/3/2 (the robot's), 1/1/2, 0.5/0.5/1,
#   nominal and with 2 deg of play; the servo limited to 450 deg/s (the real one manages about 500 unloaded).
# Score: python score_seq.py sp1 --step 48 --tab -26.9,14.7 (the leg check runs on its PASS runs).
param([int]$MaxJobs = 14, [string]$Only = "")
$common = "'lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'cmd',[0 0],'addMass',revK_masses(),'tabShiftMM',-4,'phiRun',struct('deg',-18,'out',4,'fin',0.5,'scale',0.25,'ref',1),'hipRollDegNm',15,'servoRateDps',450"
$gaits = [ordered]@{ g100 = @('results_bal_Bd48', 1.0); g80 = @('results_bal_Bd48t80', 0.8); g65 = @('results_bal_Bd48t65', 0.65); g50 = @('results_bal_Bd48t50', 0.5) }
$var = [ordered]@{ nom = "'jointPlayDeg',1"; pl2 = "'jointPlayDeg',2" }
$timing = @(@(4, 3, 2), @(1, 1, 2), @(0.5, 0.5, 1))
$inv = [cultureinfo]::InvariantCulture
$c = [ordered]@{}
foreach ($g in $gaits.Keys) {
  $dir = $gaits[$g][0]; $s = [double]$gaits[$g][1]
  foreach ($tm in $timing) {
    $p = $tm[0]; $f = $tm[1]; $b = $tm[2]
    foreach ($v in $var.Keys) {
      $tEnd = [Math]::Ceiling(4 + 2 + 4 * (4.3 * $s + $p + $f + $b) + 4)
      $tag = "$($g)_p$(($p.ToString($inv)) -replace '\.','')f$(($f.ToString($inv)) -replace '\.','')b$($b)_$v"
      $c[$tag] = "'gaitDir','$dir'," + $common + ",$($var[$v]),'tEnd',$tEnd,'fwSeq',struct('steps',4,'standS',4,'stopPh',$((3.38 * $s).ToString($inv)),'pauseS',$($p.ToString($inv)),'finS',$($f.ToString($inv)),'betweenS',$b)"
    }
  }
}
if ($Only) { foreach ($k in @($c.Keys)) { if ($k -notlike $Only) { $c.Remove($k) } } }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/sp1_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix sp1 -MaxJobs $MaxJobs }
"batch sp1 done"
