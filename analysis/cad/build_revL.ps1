# build_revL.ps1 - walker assembly rev L (2026-12-04, user: "take the most recent assembly make a new revision and run a
# materials change ... recess all of the nuts ... replace all tapped holes ... with a recessed nut. run interference checks
# on all of this. update any mass differences between models").
#  "walker assy revL.SLDASM" = copy of "walker assy revK.SLDASM" (rev K is NOT changed) with the parts of
#  build_revL_parts.ps1 and the hardware moved into their pockets:
#    101-J -> 101-K, 102-F -> 102-G, 104-J x2 -> 104-K (ABS-CF), 106-C -> 106-D, 107-C -> 107-D, 109-C -> 109-D, 110-C -> 110-D
#    shins: rev K holds 105-J on both legs; rev L holds the robot's shins: 105-M on the LEFT (+X) and 111-C on the RIGHT
#    hip-servo tab nuts   : 1.8 mm further out, into the chassis wall pockets
#    carrier nuts          : 2.2 mm up, into the floor pockets
#    holder nuts (M3)      : re-seated in the bracket's new boss pockets (same height)
#    horn screws + nuts    : turned round: screw heads on the horn (servo side), nuts in the rims' hex wells on the plate
#    knee tab screws + nuts: turned round: screw heads on the knee body's foot plate, nuts in the thigh's outer-face pockets
#    108's screws          : 8 new M2 nuts (204) in the bodies' arch pockets (the screws were threaded into the plastic)
#  Every moved or new part is locked to the body it rides on, as in rev K. Checks: nothing else moved, 0 mate errors, no
#  loose part, the interference list (rev K's is in build_revK_log.txt). Takes over a running SolidWorks only if nothing in
#  it has unsaved changes; otherwise starts a hidden one. -Show leaves the assembly open and visible.
param([switch]$Show)
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$hsa = [regex]::Match((Get-Content "$PSScriptRoot\build_revJ_hip_support.ps1" -Raw), '(?s)\$hsa = @"\r?\n(.*?)\r?\n"@').Groups[1].Value
$rka = [regex]::Match((Get-Content "$PSScriptRoot\build_revK.ps1" -Raw), '(?s)\$rka = @"\r?\n(.*?)\r?\n"@').Groups[1].Value
if (-not $hsa -or -not $rka) { throw "class HSA or RKA not found" }
$rla = @"
public static class RLA {
  static Component2 Find(ModelDoc2 doc, string name) {
    foreach (object o in (object[])((AssemblyDoc)doc).GetComponents(true)) { Component2 c = (Component2)o; if (c.Name2 == name) return c; }
    return null;
  }
  // replace ONE instance (the other instances of the same file stay)
  public static string ReplaceOne(ModelDoc2 doc, string name, string path) {
    Component2 c = Find(doc, name); if (c == null) return "replace one: " + name + " not found";
    doc.ClearSelection2(true); c.Select4(false, null, false);
    bool ok = ((AssemblyDoc)doc).ReplaceComponents2(path, "", false, 0, true);
    return "replace " + name + " (this instance only) -> " + System.IO.Path.GetFileName(path) + ": " + ok;
  }
  // take one seed component out of a MirrorComponent feature (its mirrored copy disappears with it)
  public static string Unmirror(ModelDoc2 doc, string featName, string comp) {
    Feature f = (Feature)doc.FirstFeature(); while (f != null && f.Name != featName) f = (Feature)f.GetNextFeature();
    if (f == null) return "unmirror: feature " + featName + " not found";
    MirrorComponentFeatureData md = (MirrorComponentFeatureData)f.GetDefinition();
    md.AccessSelections(doc, null);
    object[] cs = (object[])md.ComponentsToInstanceAlignToComponentOrigin; int[] ors = (int[])md.ComponentOrientationsAlignToComponentOrigin;
    var nc = new List<object>(); var no = new List<int>(); string kept = "";
    for (int i = 0; i < cs.Length; i++) { Component2 c = (Component2)cs[i]; if (c.Name2 == comp) continue; nc.Add(c); kept += c.Name2 + "; "; if (ors != null && i < ors.Length) no.Add(ors[i]); }
    if (nc.Count == cs.Length) { md.ReleaseSelectionAccess(); return "unmirror: " + comp + " is not mirrored by " + featName + " (FAILED)"; }
    var dw = new System.Runtime.InteropServices.DispatchWrapper[nc.Count];       // a plain object[] is refused by ModifyDefinition
    for (int i = 0; i < nc.Count; i++) dw[i] = new System.Runtime.InteropServices.DispatchWrapper(nc[i]);
    md.ComponentsToInstanceAlignToComponentOrigin = dw;
    if (ors != null) md.ComponentOrientationsAlignToComponentOrigin = no.ToArray();
    bool ok = f.ModifyDefinition(md, doc, null);
    return "unmirror: " + comp + " taken out of " + featName + ": " + ok + (ok ? "" : " FAILED") + "; still mirrored: " + kept;
  }
  public static string FileOf(ModelDoc2 doc, string name) {
    Component2 c = Find(doc, name); if (c == null) return "";
    return System.IO.Path.GetFileNameWithoutExtension(c.GetPathName());
  }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '') + "`n" + $hsa + "`n" + $rka + "`n" + $rla) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$log = @("build_revL $(Get-Date -Format s)")
$asmK = Join-Path $np "walker assy revK.SLDASM"; $asmL = Join-Path $np "walker assy revL.SLDASM"
$PF = @{ ch = "101-K arduino chassis nut pockets"; br = "102-G battery drop bracket nut bosses"; th = "104-K thigh linkage nut wells CF"
        shL = "105-M shin left nut wells CF"; shR = "111-C shin right nut wells CF"; b106 = "106-D hip support body left nut pockets"
        b107 = "107-D hip support body right nut pockets"; b109 = "109-D knee support body left nut pockets"; b110 = "110-D knee support body right nut pockets"
        nut = "204-A M2 hex nut" }
foreach ($k in $PF.Keys) { $f = Join-Path $np "$($PF[$k]).SLDPRT"; if (-not (Test-Path $f)) { throw "missing $f" } }
function path([string]$k) { Join-Path $np "$($PF[$k]).SLDPRT" }
function L2A($tf, [double[]]$l) { ,[double[]]@(0..2 | ForEach-Object { $l[0] * $tf[$_] + $l[1] * $tf[3 + $_] + $l[2] * $tf[6 + $_] + $tf[9 + $_] }) }
function cross([double[]]$a, [double[]]$b) { ,[double[]]@(($a[1] * $b[2] - $a[2] * $b[1]), ($a[2] * $b[0] - $a[0] * $b[2]), ($a[0] * $b[1] - $a[1] * $b[0])) }
function neg([double[]]$a) { ,[double[]]@((-$a[0]), (-$a[1]), (-$a[2])) }
function rows([double[]]$x, [double[]]$y) { $z = cross $x $y; ,[double[]]@($x[0], $x[1], $x[2], $y[0], $y[1], $y[2], $z[0], $z[1], $z[2]) }
function ax($tf, [int]$i) { ,[double[]]@($tf[3 * $i], $tf[3 * $i + 1], $tf[3 * $i + 2]) }
function dist([double[]]$a, [double[]]$b) { [Math]::Sqrt(($a[0] - $b[0]) * ($a[0] - $b[0]) + ($a[1] - $b[1]) * ($a[1] - $b[1]) + ($a[2] - $b[2]) * ($a[2] - $b[2])) }

$saved = $false; $copied = $false; $a = $null
$log += [SwTools]::Connect($false)
try {
  $dirty = 0; $log += [HSA]::OpenDocs("walker assy revL", [ref]$dirty)
  if ($dirty -gt 0) { throw "a document open in SolidWorks has unsaved changes: nothing was closed or built" }
  [SwTools]::CloseAll()
  Copy-Item $asmK $asmL -Force; $copied = $true
  $a = [SwTools]::OpenEditable($asmL); if ($null -eq $a) { throw "could not open $asmL" }
  $n0 = [HSA]::Names($a); $log += "components in the copy of rev K: $($n0.Count)"
  $tf0 = @{}; foreach ($n in $n0) { $tf0[$n] = [HSA]::Tf($a, $n) }
  $bad0 = [RKA]::Bad($a); $log += "mate issues before any change: $($bad0.Count) $($bad0 -join '; ')"
  $parent = @{}
  foreach ($p in [RKA]::Pairs($a)) { $q = $p -split '\|'; if ($q[0] -like "Lock *" -and $q.Count -eq 3) { $c = $q[0].Substring(5); $parent[$c] = if ($q[1] -eq $c) { $q[2] } else { $q[1] } } }
  $log += "lock mates in the copy: $($parent.Count)"

  # ---------------- 1. parts replaced in place (the part frames are unchanged)
  $ren = @{}                                                              # old component name -> new
  function one([string]$old, [string]$key) {
    $r = [RLA]::ReplaceOne($a, $old, (path $key)); $script:log += $r
    $now = [HSA]::Names($a); $nn = @($now | Where-Object { $_ -like "$($PF[$key])-*" } | Where-Object { -not $script:ren.ContainsValue($_) })
    if ($nn.Count -ne 1) { throw "after replacing $old : expected one new $($PF[$key]) instance, found $($nn -join ', ')" }
    $script:ren[$old] = $nn[0]
  }
  $shins = @($n0 | Where-Object { $_ -like "105-J*" }); if ($shins.Count -ne 2) { throw "expected two 105-J shins" }
  $chOld = @($n0 | Where-Object { $_ -like "101-J*" })[0]; $midX = $tf0[$chOld][9]
  # The left leg is the team's MirrorComponent1 of the right leg (thigh, shin, both servos). One part cannot serve both
  # shins any more (105-M left, 111-C right), so the right shin is taken out of the mirror (its mirrored left copy goes
  # with it), 105-M is put where the left shin was and locked to the left thigh. The left knee therefore no longer follows
  # the right knee when the right leg is posed; the left hip still does.
  $shR = @($shins | Where-Object { $tf0[$_][9] -lt $midX })[0]; $shLold = @($shins | Where-Object { $tf0[$_][9] -gt $midX })[0]
  $thLold = @($n0 | Where-Object { $_ -like "104-J*" } | Where-Object { $tf0[$_][9] -gt $midX })[0]
  $r = [RLA]::Unmirror($a, "MirrorComponent1", $shR); $log += $r; if ($r -match 'FAILED') { throw $r }
  [HSA]::Rebuild($a)
  if ([HSA]::Names($a) -contains $shLold) { throw "the mirrored left shin is still there after the unmirror" }
  $t = $tf0[$shLold]
  $r = [SwBuild]::Add($a, (path "shL"), $t[9] / 1000, $t[10] / 1000, $t[11] / 1000); if ($r -notmatch '^added (.*)$') { throw "ADD FAILED: $r" }
  $nl = $Matches[1]; $null = [SwBuild]::Place($a, $nl, [double[]]$t[0..8], $t[9] / 1000, $t[10] / 1000, $t[11] / 1000)
  $lk = [HSA]::LockTo($a, $nl, $thLold); $log += "  $nl put where $shLold was, locked to ${thLold}: $lk"; if ($lk -ne "ok") { throw "lock failed on $nl" }
  $ren[$shLold] = $nl; $parent[$nl] = $thLold
  $log += [RLA]::ReplaceOne($a, $shR, (path "shR"))
  $nr = @([HSA]::Names($a) | Where-Object { $_ -like "$($PF.shR)-*" }); if ($nr.Count -ne 1) { throw "right shin: $($nr -join ', ')" }
  $ren[$shR] = $nr[0]
  foreach ($s in $shins) { $log += "  $s -> $($ren[$s]) (file $([RLA]::FileOf($a, $ren[$s])))" }
  $thighs = @($n0 | Where-Object { $_ -like "104-J*" })
  # (the left thigh is the mirror of the right one: one replacement changes both)
  $log += [RLA]::ReplaceOne($a, @($thighs | Where-Object { $_ -like "*-1" })[0], (path "th"))
  [HSA]::Rebuild($a)                                                      # the mirror makes the left copy on the rebuild
  $nowT = [HSA]::Names($a)
  $newT = @($nowT | Where-Object { $_ -like "$($PF.th)-*" })
  if ($newT.Count -ne 2) {
    $old2 = @($nowT | Where-Object { $_ -like "104-J*" })
    $log += "  after the seed thigh: 104-K: $($newT -join ', '); 104-J left: $($old2 -join ', ')"
    foreach ($o in $old2) { $log += [RLA]::ReplaceOne($a, $o, (path "th")) }
    [HSA]::Rebuild($a); $nowT = [HSA]::Names($a); $newT = @($nowT | Where-Object { $_ -like "$($PF.th)-*" })
  }
  if ($newT.Count -ne 2) { throw "thighs after the replacement: $($newT -join ', ') / $(@($nowT | Where-Object { $_ -like '104-*' }) -join ', ')" }
  foreach ($t in $thighs) {                                               # matched by side (the mirrored copy may get a new number)
    $want = [Math]::Sign($tf0[$t][9] - $midX)
    $ren[$t] = @($newT | Where-Object { [Math]::Sign(([HSA]::Tf($a, $_))[9] - $midX) -eq $want })[0]
    $log += "  $t -> $($ren[$t])"
  }
  one (@($n0 | Where-Object { $_ -like "101-J*" })[0]) "ch"
  one (@($n0 | Where-Object { $_ -like "102-F*" })[0]) "br"
  one (@($n0 | Where-Object { $_ -like "106-C*" })[0]) "b106"
  one (@($n0 | Where-Object { $_ -like "107-C*" })[0]) "b107"
  one (@($n0 | Where-Object { $_ -like "109-C*" })[0]) "b109"
  one (@($n0 | Where-Object { $_ -like "110-C*" })[0]) "b110"
  function nn([string]$n) { if ($ren.ContainsKey($n)) { $ren[$n] } else { $n } }
  [HSA]::Rebuild($a)
  $bad1 = [RKA]::Bad($a); $log += "mate issues after the replacements: $($bad1.Count) $($bad1 -join '; ')"
  $thM = nn (@($thighs | Where-Object { $_ -like "*-1" })[0])
  foreach ($m in @($bad1 | Where-Object { $_ -like "Concentric3*" })) { $log += [HSA]::FixHipMate($a, ($m -replace ' \(code.*$', ''), $thM) }
  foreach ($m in @([RKA]::Bad($a) | Where-Object { $_ -like "Lock *" })) {
    $mn = $m -replace ' \(code.*$', ''; $c = $mn.Substring(5)
    $ok = [RKA]::DeleteMate($a, $mn); $lk = [HSA]::LockTo($a, (nn $c), (nn $parent[$c])); $log += "  re-made $mn (deleted $ok): $lk"
  }
  [HSA]::Rebuild($a)
  $left = [RKA]::Bad($a); $log += "mate issues after the repairs: $($left.Count) $($left -join '; ')"
  # nothing may have moved yet
  $mv = 0.0; $who = ""
  foreach ($n in $n0) { $t1 = [HSA]::Tf($a, (nn $n)); if ($null -eq $t1) { continue }
    $d = (0..11 | ForEach-Object { [Math]::Abs($t1[$_] - $tf0[$n][$_]) } | Measure-Object -Maximum).Maximum; if ($d -gt $mv) { $mv = $d; $who = $n } }
  $log += "after the replacements, the largest change of any component's place: $('{0:F4}' -f $mv) $who"
  if ($mv -gt 0.01) { throw "a component moved in the replacements: $who" }

  # ---------------- 2. hardware into the pockets: lock off, new place, lock on (same parent)
  $moved = @{}
  function Move-Hw([string]$n, [double[]]$rot, [double[]]$pos, [string]$what) {
    $par = nn $script:parent[$n]; if (-not $par) { throw "$n has no lock mate: parent unknown" }
    $ok = [RKA]::DeleteMate($a, "Lock $n")
    $null = [SwBuild]::Place($a, $n, $rot, $pos[0] / 1000, $pos[1] / 1000, $pos[2] / 1000)
    $lk = [HSA]::LockTo($a, $n, $par); if ($lk -ne "ok") { throw "lock failed on $n : $lk" }
    $t1 = [HSA]::Tf($a, $n); $off = (0..2 | ForEach-Object { [Math]::Abs($t1[9 + $_] - $pos[$_]) } | Measure-Object -Maximum).Maximum
    $script:moved[$n] = @($rot, $pos)
    $script:log += "{0,-30} {1,-46} lock off {2}, placed ({3:F2}, {4:F2}, {5:F2}) off by {6:F4}, locked to {7}" -f $n, $what, $ok, $pos[0], $pos[1], $pos[2], $off, $par
  }
  function near([string]$pat, [double[]]$p, [double]$tol) {
    $hit = @($n0 | Where-Object { $_ -like $pat } | Where-Object { (dist ([double[]]$tf0[$_][9..11]) $p) -lt $tol })
    if ($hit.Count -ne 1) { throw "expected one $pat near ($($p -join ', ')), found $($hit.Count): $($hit -join ', ')" }
    $hit[0]
  }
  $chN = nn (@($n0 | Where-Object { $_ -like "101-J*" })[0]); $tc = [HSA]::Tf($a, $chN)
  $brN = nn (@($n0 | Where-Object { $_ -like "102-F*" })[0]); $tb = [HSA]::Tf($a, $brN)
  # links: horn screws and nuts turned round
  $links = @([HSA]::Names($a) | Where-Object { $_ -like "$($PF.th)-*" -or $_ -like "$($PF.shL)-*" -or $_ -like "$($PF.shR)-*" })
  $log += "links now: $($links -join ', ')"
  if ($links.Count -ne 4) { throw "expected 4 links" }
  foreach ($ln in $links) {
    $tf = [HSA]::Tf($a, $ln); $ex = ax $tf 0; $ey = ax $tf 1
    foreach ($z in 86.5, 113.5) {
      $s = near "205-A*" (L2A $tf @(0, 0, $z)) 0.6; $nut = near "204-A*" (L2A $tf @(0, 5, $z)) 0.6
      Move-Hw $s (rows $ex $ey) (L2A $tf @(0, 5, $z)) "horn screw, head on the horn, $ln z$z"
      Move-Hw $nut (rows $ex (neg $ey)) (L2A $tf @(0, 0, $z)) "horn nut in the well, $ln z$z"
    }
  }
  # thighs: knee-servo tab screws and nuts turned round
  foreach ($t in $thighs) {
    $ln = nn $t; $tf = [HSA]::Tf($a, $ln); $ex = ax $tf 0; $ey = ax $tf 1
    foreach ($z in -9.1, 19.9) {
      $s = near "211-A*" (L2A $tf @(0, 0, $z)) 0.6; $nut = near "204-A*" (L2A $tf @(0, 10, $z)) 0.6
      Move-Hw $s (rows $ex $ey) (L2A $tf @(0, 10, $z)) "knee tab screw, head on the knee body, $ln z$z"
      Move-Hw $nut (rows $ex (neg $ey)) (L2A $tf @(0, 1.8, $z)) "knee tab nut in the thigh's pocket, $ln z$z"
    }
  }
  # chassis: hip-servo tab nuts into the wall pockets, carrier nuts into the floor pockets
  foreach ($s in 1, -1) { foreach ($z in 9.0, -20.0) {
    $nut = near "204-A*" (L2A $tc @(($s * 41), 28.1, $z)) 0.6
    Move-Hw $nut (rows @(0, 1, 0) @((-$s), 0, 0)) (L2A $tc @(($s * 42.8), 28.1, $z)) "hip tab nut in the wall pocket, side $s z$z"
  } }
  foreach ($sx in 1, -1) { foreach ($sz in 1, -1) {
    $nut = near "208-A*" (L2A $tc @(($sx * 37.3), -12, ($sz * 22.3))) 0.6
    Move-Hw $nut (rows @(1, 0, 0) @(0, -1, 0)) (L2A $tc @(($sx * 37.3), -9.8, ($sz * 22.3))) "carrier nut in the floor pocket $sx $sz"
  } }
  # bracket: the holder's M3 nuts in the boss pockets
  foreach ($z in 18.0, -18.0) {
    $hit = @($n0 | Where-Object { $_ -like "201-A*" } | Where-Object { $t = $tf0[$_]; [Math]::Abs($t[11] - (L2A $tb @(0, -16, $z))[2]) -lt 1.0 -and [Math]::Abs($t[10] - (L2A $tb @(0, -16, $z))[1]) -lt 2.5 })
    if ($hit.Count -ne 1) { throw "holder nut at z $z not found ($($hit.Count))" }
    Move-Hw $hit[0] (rows @(1, 0, 0) @(0, 1, 0)) (L2A $tb @(0, -17, $z)) "holder nut in the boss pocket z$z"
  }

  # ---------------- 3. new nuts on 108's screws, in the bodies' arch pockets
  $bodies = @($n0 | Where-Object { $_ -match '^(106|107|109|110)-C' })
  foreach ($b in $bodies) {
    $bn = nn $b; $tf = [HSA]::Tf($a, $bn); $par = nn $parent[$b]
    $hipB = $b -match '^(106|107)'
    foreach ($y in -7.5, -13.0) {
      # 2026-12-05: the pocket is cut up into the arch from its underside (build_revL_parts.ps1): the nut sits against the
      # pocket's roof (hip X 22.4, knee X 24.5) and runs down from it, so the screw pulls it into the plastic
      $roof = if ($hipB) { 22.4 } else { 24.5 }
      $pos = L2A $tf @($roof, $y, 0); $rot = rows (ax $tf 2) (neg (ax $tf 0))
      if ($hipB) {                                                          # hip: 108's screw M2 x 8 -> M2 x 10 (206), same place
        $old = near "205-A*" (L2A $tf @(30.5, $y, 0)) 0.6; $t5 = $tf0[$old]
        $log += [HSA]::Delete($a, $old)
        $r = [SwBuild]::Add($a, (Join-Path $np "206-A M2x10 pan head screw.SLDPRT"), $t5[9] / 1000, $t5[10] / 1000, $t5[11] / 1000)
        if ($r -notmatch '^added (.*)$') { throw "ADD FAILED: $r" }
        $sn = $Matches[1]; $null = [SwBuild]::Place($a, $sn, [double[]]$t5[0..8], $t5[9] / 1000, $t5[10] / 1000, $t5[11] / 1000)
        $lk = [HSA]::LockTo($a, $sn, $par); if ($lk -ne "ok") { throw "lock failed on $sn" }
        $moved[$sn] = @([double[]]$t5[0..8], [double[]]$t5[9..11]); $moved[$old] = $null
        $log += "{0,-30} {1,-46} in place of {2}, locked to {3}" -f $sn, "M2x10 for 108's screw, $bn Y$y", $old, $par
      }
      $r = [SwBuild]::Add($a, (path "nut"), $pos[0] / 1000, $pos[1] / 1000, $pos[2] / 1000)
      if ($r -notmatch '^added (.*)$') { throw "ADD FAILED: $r" }
      $n = $Matches[1]; $null = [SwBuild]::Place($a, $n, $rot, $pos[0] / 1000, $pos[1] / 1000, $pos[2] / 1000)
      $lk = [HSA]::LockTo($a, $n, $par); if ($lk -ne "ok") { throw "lock failed on $n" }
      $moved[$n] = @($rot, $pos)
      $log += "{0,-30} {1,-46} placed ({2:F2}, {3:F2}, {4:F2}), locked to {5}" -f $n, "new nut, 108's screw, $bn Y$y", $pos[0], $pos[1], $pos[2], $par
    }
  }

  # ---------------- 4. checks
  [HSA]::Rebuild($a)
  $now = [HSA]::Names($a); $bad = @()
  $mv = 0.0; $who = ""
  foreach ($n in $n0) { if ($moved.ContainsKey($n)) { continue }; $t1 = [HSA]::Tf($a, (nn $n))
    $d = (0..11 | ForEach-Object { [Math]::Abs($t1[$_] - $tf0[$n][$_]) } | Measure-Object -Maximum).Maximum; if ($d -gt $mv) { $mv = $d; $who = $n } }
  $log += "parts not meant to move: largest change of place $('{0:F4}' -f $mv) (mm or direction cosine) $who"
  if ($mv -gt 0.01) { $bad += "a part moved" }
  $mv2 = 0.0; foreach ($n in @($moved.Keys)) { if ($null -eq $moved[$n]) { continue }; $t1 = [HSA]::Tf($a, $n); $w = $moved[$n]
    $d = [Math]::Max(((0..8 | ForEach-Object { [Math]::Abs($t1[$_] - $w[0][$_]) }) | Measure-Object -Maximum).Maximum, ((0..2 | ForEach-Object { [Math]::Abs($t1[9 + $_] - $w[1][$_]) }) | Measure-Object -Maximum).Maximum)
    if ($d -gt $mv2) { $mv2 = $d } }
  $log += "moved and new parts ($($moved.Count)): largest difference from where they were put $('{0:F4}' -f $mv2)"
  if ($mv2 -gt 0.01) { $bad += "a moved part is not where it was put" }
  $loose = @($now | Where-Object { $_ -notmatch '^(10[1-5]-|111-|ServoMotor)' } | Where-Object { [HSA]::State($a, $_) -eq "loose" })
  $log += "parts only placed by their position: $($loose.Count) $($loose -join ', ')"
  if ($loose.Count) { $bad += "loose parts" }
  $cnt = { param($pat) @($now | Where-Object { $_ -like $pat }).Count }
  $log += "components now: $($now.Count) (rev K $($n0.Count) + 8 nuts): 101-K x$(& $cnt '101-K*'), 102-G x$(& $cnt '102-G*'), 104-K x$(& $cnt '104-K*'), 105-M x$(& $cnt '105-M*'), 111-C x$(& $cnt '111-C*'), 106-D x$(& $cnt '106-D*'), 107-D x$(& $cnt '107-D*'), 109-D x$(& $cnt '109-D*'), 110-D x$(& $cnt '110-D*'), 204 x$(& $cnt '204-A*'), 205 x$(& $cnt '205-A*'), 206 x$(& $cnt '206-A*'), 211 x$(& $cnt '211-A*'), 208 x$(& $cnt '208-A*'), 201 x$(& $cnt '201-A*'); old revs left: $(@($now | Where-Object { $_ -match '^(101-J|102-F|104-J|105-J|106-C|107-C|109-C|110-C)' }).Count)"
  if ($now.Count -ne $n0.Count + 8) { $bad += "component count" }
  $me = [SwBuild]::MateErrors($a); $log += $me
  if ($me -notmatch 'warnings: 0') { $bad += "mates" }
  $log += [SwBuild]::Interference($a)
  $log += [SwTools]::ExportViews($a, $np, "assembly_revL")
  if ($bad.Count) { throw "check failed for: $($bad -join ', '). The assembly was NOT saved." }
  $log += [SwBuild]::Save($a); $saved = $true
  [SwTools]::CloseAll()
} catch { $log += "ERROR: $_ $($_.ScriptStackTrace)" }
finally {
  if ($Show -and $saved) {
    try { $a = [SwTools]::OpenEditable($asmL); [HSA]::Show($a); $log += "left open and visible in SolidWorks: $(Split-Path $asmL -Leaf)" } catch { $log += "could not show the assembly: $_"; [SwTools]::Quit() }
  } else { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() }
  if ($copied -and -not $saved -and (Test-Path $asmL)) { Remove-Item $asmL -Force; $log += "removed the unfinished $(Split-Path $asmL -Leaf)" }
}
$log | Out-File (Join-Path $PSScriptRoot "build_revL_log.txt") -Encoding utf8
$log
