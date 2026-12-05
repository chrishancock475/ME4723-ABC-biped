# run_tw1.ps1 - TAB LENGTH AND FOOT WIDTH SWEEP (2026-12-05; user: "also sweep tab length and foot width"). Same build and
# tests as run_sr1.ps1 (printed R200 sole; its baseline runs are sr1_*_R200). New sim options: tabLenScale (the inward tab
# stretched fore-aft about its middle; tab ends before the -4 mm shift -22.9 .. 18.7 -> -2.1 +- 20.8 x scale) and footOutMM
# (the foot's outer edge moved out). Score: score_hold.py tw1_hd ; score_seq.py tw1_st_*_T<scale> with the matching --tab
# (scale 0.75: -21.7,9.5; 1.25: -32.1,19.9; 1.5: -37.3,25.1; width runs: -26.9,14.7) --step 48 ; leg check on the st runs.
param([int]$MaxJobs = 6, [string]$Only = "")
$common = "'gaitDir','results_bal_Bd48','lqrInDeg',6,'lqrArcMM',30,'standFrac',0.5,'lqrScale',0.75,'lqrKneeScale',1,'kneeSsOnly',true,'fwStart',[0.5 1 0.15],'standTrim',0.6,'soleFacets',true,'cmd',[0 0],'jointPlayDeg',1,'addMass',revK_masses(),'tabShiftMM',-4,'hipRollDegNm',15"
$phi = [ordered]@{ s100r1 = "'scale',1,'ref',1"; s50r1 = "'scale',0.5,'ref',1" }
$test = [ordered]@{
  hd = ",'tEnd',22,'fwSeq',struct('steps',1,'standS',4,'stopPh',1.74,'pauseS',6,'finS',3,'betweenS',1)"
  st = ",'tEnd',32,'fwSeq',struct('steps',2,'standS',4,'stopFrac',0.64,'pauseS',1.5,'finS',3,'betweenS',1)"
}
$geo = [ordered]@{ T075 = "'tabLenScale',0.75"; T125 = "'tabLenScale',1.25"; T150 = "'tabLenScale',1.5"; Wm5 = "'footOutMM',-5"; Wp5 = "'footOutMM',5"; Wp10 = "'footOutMM',10" }
$c = [ordered]@{}
foreach ($t in $test.Keys) { foreach ($p in $phi.Keys) { foreach ($g in $geo.Keys) {
  $c["${t}_${p}_${g}"] = $common + ",$($geo[$g]),'phiRun',struct('deg',-18,'out',4,'fin',0,$($phi[$p]))" + $test[$t]
} } }
if ($Only) { foreach ($k in @($c.Keys)) { if ($k -notlike $Only) { $c.Remove($k) } } }
foreach ($k in @($c.Keys)) { if (Test-Path "$PSScriptRoot/results_physics/tw1_$k/motion.csv") { $c.Remove($k) } }
"$($c.Count) cases to run"
if ($c.Count -gt 0) { & "$PSScriptRoot/run_tune_walk.ps1" -Cases $c -WalkS 14 -Prefix tw1 -MaxJobs $MaxJobs }
"batch tw1 done"
