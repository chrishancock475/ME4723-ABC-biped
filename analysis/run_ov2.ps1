# run_ov2.ps1 - OVERNIGHT 2026-12-06, part 2. Batch ov1 (49 runs) finished every four-step sequence, down to a landing wait of
# 0.5 s and a finish move of 1 s, so this batch looks for the limit:
#   - the landing wait, the rotation fade (phi out), the finish move and the stand between steps shortened TOGETHER;
#   - each timing against build errors AND against what the sim normally leaves out: gyro noise, servo dead time, a sloping
#     floor, an IMU offset, and a combined worst case (right knee -1, left knee +1, 2 deg play, hips 20 deg/N m).
# Names: p<pause>f<finish>b<between>o<phi out>_<variation>. Score: score_seq.py ov2 --step 48 --tab -26.9,14.7
param([int]$MaxJobs = 14, [string]$Only = "")
$common = "'gaitDir','results_bal_Bd48','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'cmd',[0 0],'addMass',revK_masses(),'tabShiftMM',-4"
$b = "'jointPlayDeg',1,'hipRollDegNm',15"
$var = [ordered]@{
  nom  = $b
  kRm1 = "$b,'zeroErrDeg',[0 0 0 -1]"
  kRp1 = "$b,'zeroErrDeg',[0 0 0 1]"
  pl2  = "'jointPlayDeg',2,'hipRollDegNm',15"
  wc   = "'jointPlayDeg',2,'hipRollDegNm',20,'zeroErrDeg',[0 1 0 -1]"
  gn   = "$b,'gyroNoiseDps',2"
  sd   = "$b,'servoDelayMs',20"
  up   = "$b,'pitchDeg',-1"
  dn   = "$b,'pitchDeg',1"
  io   = "$b,'imuOffDeg',1"
}
$timing = @(@(4, 3, 2, 4), @(1, 1, 2, 4), @(1, 1, 2, 1), @(1, 1, 1, 1), @(0.5, 1, 1, 1), @(0, 1, 1, 1), @(0.5, 0.5, 0.5, 0.5))
$c = [ordered]@{}
function S($x) { $x.ToString([cultureinfo]::InvariantCulture) }
foreach ($tm in $timing) {
  $p = $tm[0]; $f = $tm[1]; $bt = $tm[2]; $o = $tm[3]; $old = ($o -eq 4)
  foreach ($v in $var.Keys) {
    if ($old -and $v -in @('nom', 'kRm1', 'kRp1', 'pl2')) { continue }   # those are in ov1
    $tEnd = [Math]::Ceiling(4 + 2 + 4 * (4.3 + $p + $f + $bt) + 4)
    $n = "p$((S $p) -replace '\.','')f$((S $f) -replace '\.','')b$((S $bt) -replace '\.','')o$((S $o) -replace '\.','')_$v"
    $c[$n] = $common + ",$($var[$v]),'tEnd',$tEnd,'phiRun',struct('deg',-18,'out',$(S $o),'fin',0.5,'scale',0.25,'ref',1),'fwSeq',struct('steps',4,'standS',4,'stopPh',3.38,'pauseS',$(S $p),'finS',$(S $f),'betweenS',$(S $bt))"
  }
}
if ($Only) { foreach ($k in @($c.Keys)) { if ($k -notlike $Only) { $c.Remove($k) } } }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/ov2_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix ov2 -MaxJobs $MaxJobs }
"batch ov2 done"
