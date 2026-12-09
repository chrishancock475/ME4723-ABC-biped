# run_fl1.ps1 - FLOOR SLOPE, 2026-12-06 (user: "figure out how to make the robot walk on slightly unlevel surfaces ... a way to
# calibrate for it and then change some parameters ... so the robot is always balanced on the tabs").
# The robot's working walk of 2026-12-05 in the sim, four steps, as batch ov1 p4f3_nom (Bd48, balance x0.75, quarter chassis
# rotation, pause 4 s, finish 3 s, 1 deg play, rev K masses), on a floor tilted fore-aft (pitchDeg) or sideways (rollDeg).
# The sim's IMU reads the pitch from the FLOOR; the real one reads it from gravity, so imuOffDeg = -pitchDeg makes it real.
#   raw   as the robot is today: plumb balance, plumb standing trim
#   trim  the stance set square to the floor (firmware: contact hold with fl_p), balance plumb (fl_bal 0)
#   half  the same with the balance half way to the floor (fl_bal 0.5)
#   full  stance and balance both square to the floor (fl_bal 1)
#   bal   balance square to the floor, standing trim plumb
#   rollN sideways slope, nothing to compensate with
# Score: score_seq.py fl1 --step 48 --tab -26.9,14.7 (the leg check runs on its PASS runs).
param([int]$MaxJobs = 14, [string]$Only = "")
$common = "'gaitDir','results_bal_Bd48','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'cmd',[0 0],'addMass',revK_masses(),'tabShiftMM',-4,'phiRun',struct('deg',-18,'out',4,'fin',0.5,'scale',0.25,'ref',1),'jointPlayDeg',1,'hipRollDegNm',15"
$seq = "'tEnd',60,'fwSeq',struct('steps',4,'standS',4,'stopPh',3.38,'pauseS',4,'finS',3,'betweenS',2)"
function N([double]$x) { $x.ToString([cultureinfo]::InvariantCulture) }
function T([double]$x) { ((N $x) -replace '-', 'm') -replace '\.', '' }
$c = [ordered]@{}
$c["level"] = "$common,$seq"
foreach ($s in @(-2, -1, -0.5, 0.5, 1, 2)) {
  $o = "'pitchDeg',$(N $s),'imuOffDeg',$(N (-$s))"
  $c["p$(T $s)_raw"]  = "$common,$o,$seq"
  $c["p$(T $s)_trim"] = "$common,$o,'flTrimDeg',$(N (-$s)),$seq"
  $c["p$(T $s)_half"] = "$common,$o,'flTrimDeg',$(N (-$s)),'flBalDeg',$(N (-0.5 * $s)),$seq"
  $c["p$(T $s)_full"] = "$common,$o,'flTrimDeg',$(N (-$s)),'flBalDeg',$(N (-$s)),$seq"
  $c["p$(T $s)_bal"]  = "$common,$o,'flBalDeg',$(N (-$s)),$seq"
}
foreach ($r in @(-2, -1, -0.5, 0.5, 1, 2)) { $c["r$(T $r)"] = "$common,'rollDeg',$(N $r),$seq" }
if ($Only) { foreach ($k in @($c.Keys)) { if ($k -notlike $Only) { $c.Remove($k) } } }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/fl1_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix fl1 -MaxJobs $MaxJobs }
"batch fl1 done"
