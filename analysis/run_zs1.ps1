# run_zs1.ps1 - SERVO ZERO ERRORS AND THE FINISH MOVE (2026-12-07). On the robot the master walk (zeros of 2026-12-05)
# falls BACKWARD in the finish move of step 1 since the left leg was refitted (1 of 5 on 2026-12-06/07), with the same
# readings as the good runs up to that point. Which joint's zero error does that in the sim, how much, and which setting
# (rotation share kept in the finish, phi fin) moves the margin? zeroErrDeg = [LH LK RH RK], + as in the sim.
# Comparisons only: the sim has no contact hold and lets the legs pass through each other.
# Score: score_seq.py zs1 --step 48 --tab -26.9,14.7
param([int]$MaxJobs = 14, [string]$Only = "")
$common = "'gaitDir','results_bal_Bd48','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'cmd',[0 0],'addMass',revK_masses(),'tabShiftMM',-4,'phiRun',struct('deg',-18,'out',4,'fin',0.5,'scale',0.25,'ref',1),'jointPlayDeg',1,'hipRollDegNm',15"
$seq = "'tEnd',60,'fwSeq',struct('steps',4,'standS',4,'stopPh',3.38,'pauseS',4,'finS',3,'betweenS',2)"
function N([double]$x) { $x.ToString([cultureinfo]::InvariantCulture) }
function T([double]$x) { ((N $x) -replace '-', 'm') -replace '\.', '' }
$c = [ordered]@{}
$c["nom"] = "$common,$seq"
$names = @('LH','LK','RH','RK')
for ($j = 0; $j -lt 4; $j++) {
  foreach ($e in @(-2, -1, 1, 2)) {
    $z = @(0,0,0,0); $z[$j] = $e
    $c["$($names[$j])$(T $e)"] = "$common,'zeroErrDeg',[$(($z | ForEach-Object { N $_ }) -join ' ')],$seq"
  }
}
foreach ($f in @(0, 0.25, 0.75, 1)) { $c["fin$(T $f)"] = ($common -replace "'fin',0.5", "'fin',$(N $f)") + ",$seq" }
if ($Only) { foreach ($k in @($c.Keys)) { if ($k -notlike $Only) { $c.Remove($k) } } }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/zs1_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix zs1 -MaxJobs $MaxJobs }
"batch zs1 done"
