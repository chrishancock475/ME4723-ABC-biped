# run_fl2.ps1 - FLOOR SLOPE, part 2 (2026-12-06). Batch fl1: on a floor that falls away ahead by 1 deg or more the robot
# falls FORWARD at the unlock (1.5 to 3.9 s), before the standing trim or the balance reference can act, in every variant.
# Here: the knees preloaded before the unlock (zeroErrDeg on both knees stands in for a k_trim preset = fl_p x a gain),
# IMU real (imuOffDeg = -pitchDeg), balance and trim plumb. Which sign and how much keeps it up, and does it then walk?
# Score: score_seq.py fl2 --step 48 --tab -26.9,14.7
param([int]$MaxJobs = 14, [string]$Only = "")
$common = "'gaitDir','results_bal_Bd48','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'cmd',[0 0],'addMass',revK_masses(),'tabShiftMM',-4,'phiRun',struct('deg',-18,'out',4,'fin',0.5,'scale',0.25,'ref',1),'jointPlayDeg',1,'hipRollDegNm',15"
$seq = "'tEnd',60,'fwSeq',struct('steps',4,'standS',4,'stopPh',3.38,'pauseS',4,'finS',3,'betweenS',2)"
function N([double]$x) { $x.ToString([cultureinfo]::InvariantCulture) }
function T([double]$x) { ((N $x) -replace '-', 'm') -replace '\.', '' }
$c = [ordered]@{}
foreach ($s in @(-1, -1.5, -2, 2)) {
  foreach ($k in @(-3, -2, -1, 1, 2, 3)) {
    $c["p$(T $s)_k$(T $k)"] = "$common,'pitchDeg',$(N $s),'imuOffDeg',$(N (-$s)),'zeroErrDeg',[0 $(N $k) 0 $(N $k)],$seq"
  }
}
if ($Only) { foreach ($k in @($c.Keys)) { if ($k -notlike $Only) { $c.Remove($k) } } }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/fl2_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix fl2 -MaxJobs $MaxJobs }
"batch fl2 done"
