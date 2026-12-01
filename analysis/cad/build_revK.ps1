# build_revK.ps1 - walker assembly rev K (2026-11-29, user: "save the current assembly, and make new revs of each part you
# change and put it in a new rev of the assembly").
#  "walker assy revK.SLDASM" = copy of "walker assy revJ hip support.SLDASM" (that file and rev J are NOT changed) with the
#  parts of build_revK_parts.ps1 in place of the ones they supersede, every one in the same place (the part frames are the
#  same):
#    thighs 104-D -> 104-E, shins 105-E -> 105-F             (replaced in place: the team's joint mates stay)
#    hip bodies 106-A -> 106-B, 107-A -> 107-B, knee bodies 109-B -> 109-C, 110-B -> 110-C, the four legs 108-B -> 108-C
#                                                            (taken out, the new rev put at the same transform and locked to
#                                                             the same parent: chassis, or the side's thigh)
#  2026-11-29 later the same day (user: "Yes, updated it"): the assembly now takes the revs that will be printed: thighs
#    104-G (flat face, 7.6 mm horn hole), shins 105-G (horn hole, wide collar slots), hip bodies 106-C / 107-C (second pad
#    over the thigh plate). The first build (104-E, 105-F, 106-B, 107-B) is in build_revK_log_first_build.txt.
#  2026-11-29 ~22:10: thighs 104-J and shins 105-J (bars unbroken end to end) in place of 104-G / 105-G; that build's log is
#    build_revK_log_104G_105G.txt.
#  Checks: no component moved, no mate error, the interference list (the old one is in build_revJ_hip_support_log.txt).
#  Takes over a running SolidWorks only if nothing in it has unsaved changes; otherwise starts a hidden one. -Show leaves
#  the new assembly open and visible.
param([switch]$Show)
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$hsa = [regex]::Match((Get-Content "$PSScriptRoot\build_revJ_hip_support.ps1" -Raw), '(?s)\$hsa = @"\r?\n(.*?)\r?\n"@').Groups[1].Value
if (-not $hsa) { throw "class HSA not found in build_revJ_hip_support.ps1" }
$rka = @"
public static class RKA {
  static IEnumerable<Feature> Mates(ModelDoc2 doc) {
    Feature f = (Feature)doc.FirstFeature();
    while (f != null) {
      if (f.GetTypeName2() == "MateGroup") { Feature m = (Feature)f.GetFirstSubFeature(); while (m != null) { yield return m; m = (Feature)m.GetNextSubFeature(); } }
      f = (Feature)f.GetNextFeature();
    }
  }
  // "mate name|component|component" for every mate (the components its two entities belong to)
  public static string[] Pairs(ModelDoc2 doc) {
    var l = new List<string>();
    foreach (Feature m in Mates(doc)) {
      Mate2 mt = m.GetSpecificFeature2() as Mate2; if (mt == null) continue; string s = m.Name;
      for (int i = 0; i < mt.GetMateEntityCount(); i++) { Component2 c = mt.MateEntity(i).ReferenceComponent; s += "|" + (c == null ? "?" : c.Name2); }
      l.Add(s);
    }
    return l.ToArray();
  }
  public static string[] Bad(ModelDoc2 doc) {
    doc.ForceRebuild3(false); var l = new List<string>();
    foreach (Feature m in Mates(doc)) { bool w; int code = m.GetErrorCode2(out w); if (code != 0 || w) l.Add(m.Name + " (code " + code + (w ? ", warning" : "") + ")"); }
    return l.ToArray();
  }
  public static bool DeleteMate(ModelDoc2 doc, string name) {
    foreach (Feature m in Mates(doc)) if (m.Name == name) { doc.ClearSelection2(true); return m.Select2(false, 0) && doc.Extension.DeleteSelection2(0); }
    return false;
  }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '') + "`n" + $hsa + "`n" + $rka) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$log = @("build_revK $(Get-Date -Format s)")
$asmOld = Join-Path $np "walker assy revJ hip support.SLDASM"; $asmK = Join-Path $np "walker assy revK.SLDASM"
$links = @(@{ old = "104-D"; file = "104-J thigh linkage unbroken bars" }, @{ old = "105-E"; file = "105-J shin and foot continuous bar" })
$swaps = @(@{ old = "106-A"; file = "106-C hip support body left" }, @{ old = "107-A"; file = "107-C hip support body right" },
           @{ old = "109-B"; file = "109-C knee support body left" }, @{ old = "110-B"; file = "110-C knee support body right" },
           @{ old = "108-B"; file = "108-C support leg round ring" })
foreach ($f in @($asmOld) + (($links + $swaps) | ForEach-Object { Join-Path $np "$($_.file).SLDPRT" })) { if (-not (Test-Path $f)) { throw "missing $f" } }
# a component of the old assembly -> its name in the new one (same instance number where the part was replaced in place)
function newName([string]$n) {
  foreach ($L in $links) { if ($n -like "$($L.old)*") { return "$($L.file)-" + ($n -replace '.*-', '') } }
  $n
}
$saved = $false; $copied = $false; $a = $null
$log += [SwTools]::Connect($false)
try {
  $dirty = 0; $log += [HSA]::OpenDocs("walker assy revK", [ref]$dirty)
  if ($dirty -gt 0) { throw "a document open in SolidWorks has unsaved changes: nothing was closed or built" }
  [SwTools]::CloseAll()
  Copy-Item $asmOld $asmK -Force; $copied = $true
  $a = [SwTools]::OpenEditable($asmK); if ($null -eq $a) { throw "could not open $asmK" }
  $n0 = [HSA]::Names($a); $log += "components in the copy: $($n0.Count)"
  $tf0 = @{}; foreach ($n in $n0) { $tf0[$n] = [HSA]::Tf($a, $n) }
  $bad0 = [RKA]::Bad($a); $log += "mate issues before any change: $($bad0.Count) $($bad0 -join '; ')"
  # who each lock mate ties to whom: "Lock <part>" joins <part> and its parent
  $parent = @{}
  foreach ($p in [RKA]::Pairs($a)) { $q = $p -split '\|'; if ($q[0] -like "Lock *" -and $q.Count -eq 3) { $c = $q[0].Substring(5); $parent[$c] = if ($q[1] -eq $c) { $q[2] } else { $q[1] } } }
  $log += "lock mates in the copy: $($parent.Count)"

  # ---------------- 1. links replaced in place
  foreach ($L in $links) {
    $olds = @($n0 | Where-Object { $_ -like "$($L.old)*" }); if ($olds.Count -ne 2) { throw "expected two $($L.old), found $($olds.Count)" }
    $log += [HSA]::ReplaceAll($a, $olds[0], (Join-Path $np "$($L.file).SLDPRT"))
    $now = [HSA]::Names($a)
    foreach ($o in $olds) { $nn = newName $o; if ($now -notcontains $nn) { throw "$nn not found after the replace (have: $(($now | Where-Object { $_ -like '10[45]-*' }) -join ', '))" } }
    if (@($now | Where-Object { $_ -like "$($L.old)*" }).Count) { throw "a $($L.old) is still in the assembly" }
  }
  [HSA]::Rebuild($a)
  $bad1 = [RKA]::Bad($a); $log += "mate issues after the links were replaced: $($bad1.Count) $($bad1 -join '; ')"
  $thM = @([HSA]::Names($a) | Where-Object { $_ -like "104-J*-1" })[0]
  foreach ($m in @($bad1 | Where-Object { $_ -like "Concentric3*" })) { $log += [HSA]::FixHipMate($a, ($m -replace ' \(code.*$', ''), $thM) }

  # ---------------- 2. bodies and legs: out, the new rev in at the same transform, locked to the same parent
  foreach ($S in $swaps) {
    $path = Join-Path $np "$($S.file).SLDPRT"
    foreach ($o in @($n0 | Where-Object { $_ -like "$($S.old)*" })) {
      $t = $tf0[$o]; $par = $parent[$o]; if (-not $par) { throw "$o has no lock mate in the old assembly: parent unknown" }
      $par = newName $par
      $log += [HSA]::Delete($a, $o)
      $r = [SwBuild]::Add($a, $path, $t[9] / 1000, $t[10] / 1000, $t[11] / 1000)
      if ($r -notmatch '^added (.*)$') { throw "ADD FAILED: $r" }
      $nn = $Matches[1]; $null = [SwBuild]::Place($a, $nn, [double[]]$t[0..8], $t[9] / 1000, $t[10] / 1000, $t[11] / 1000)
      $lk = [HSA]::LockTo($a, $nn, $par)
      $log += "{0,-34} -> {1,-38} locked to {2}: {3}" -f $o, $nn, $par, $lk
      if ($lk -ne "ok") { throw "lock failed for $nn" }
      $tf0[$nn] = $t
    }
  }

  # ---------------- 3. lock mates that lost their face on a replaced link: made again
  [HSA]::Rebuild($a)
  $bad2 = [RKA]::Bad($a); $log += "mate issues after the swaps: $($bad2.Count) $($bad2 -join '; ')"
  foreach ($m in $bad2) {
    $mn = $m -replace ' \(code.*$', ''
    if ($mn -notlike "Lock *") { continue }
    $c = $mn.Substring(5); $par = newName $parent[$c]; $cn = newName $c
    $ok = [RKA]::DeleteMate($a, $mn); $lk = [HSA]::LockTo($a, $cn, $par)
    $log += "  re-made $mn (deleted $ok): $cn to $par : $lk"
  }
  [HSA]::Rebuild($a)

  # ---------------- 4. checks
  $now = [HSA]::Names($a); $bad = @()
  $mv = 0.0; $who = ""
  foreach ($n in $n0) {
    $nn = newName $n; if ($now -notcontains $nn) { continue }                # (bodies and legs were checked by their own transform)
    $t1 = [HSA]::Tf($a, $nn); $d = (0..11 | ForEach-Object { [Math]::Abs($t1[$_] - $tf0[$n][$_]) } | Measure-Object -Maximum).Maximum
    if ($d -gt $mv) { $mv = $d; $who = $nn }
  }
  foreach ($S in $swaps) { foreach ($nn in @($now | Where-Object { $_ -like "$(($S.file -split ' ')[0])*" })) {
    $t1 = [HSA]::Tf($a, $nn); $d = (0..11 | ForEach-Object { [Math]::Abs($t1[$_] - $tf0[$nn][$_]) } | Measure-Object -Maximum).Maximum
    if ($d -gt $mv) { $mv = $d; $who = $nn } } }
  $log += "largest change of any component's place against the old assembly: $('{0:F4}' -f $mv) (mm or direction cosine) $who"
  if ($mv -gt 0.01) { $bad += "a part moved" }
  $loose = @($now | Where-Object { $_ -notmatch '^(101-J|104-|105-|ServoMotor)' } | Where-Object { [HSA]::State($a, $_) -eq "loose" })
  $log += "parts only placed by their position: $($loose.Count) $($loose -join ', ')"
  if ($loose.Count) { $bad += "loose parts" }
  $cnt = { param($pat) @($now | Where-Object { $_ -like $pat }).Count }
  $log += "components now: $($now.Count) (old assembly $($n0.Count)): 104-J x$(& $cnt '104-J*'), 105-J x$(& $cnt '105-J*'), 106-C x$(& $cnt '106-C*'), 107-C x$(& $cnt '107-C*'), 108-C x$(& $cnt '108-C*'), 109-C x$(& $cnt '109-C*'), 110-C x$(& $cnt '110-C*'); old revs left: $(@($now | Where-Object { $_ -match '^(104-D|105-E|106-A|107-A|108-B|109-B|110-B)' }).Count)"
  if ($now.Count -ne $n0.Count) { $bad += "component count" }
  $me = [SwBuild]::MateErrors($a); $log += $me
  if ($me -notmatch 'warnings: 0') { $bad += "mates" }
  $log += [SwBuild]::Interference($a)
  $log += [SwTools]::ExportViews($a, $np, "assembly_revK")
  if ($bad.Count) { throw "check failed for: $($bad -join ', '). The assembly was NOT saved." }
  $log += [SwBuild]::Save($a); $saved = $true
  [SwTools]::CloseAll()
} catch { $log += "ERROR: $_ $($_.ScriptStackTrace)" }
finally {
  if ($Show -and $saved) {
    try { $a = [SwTools]::OpenEditable($asmK); [HSA]::Show($a); $log += "left open and visible in SolidWorks: $(Split-Path $asmK -Leaf)" } catch { $log += "could not show the assembly: $_"; [SwTools]::Quit() }
  } else { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() }
  if ($copied -and -not $saved -and (Test-Path $asmK)) { Remove-Item $asmK -Force; $log += "removed the unfinished $(Split-Path $asmK -Leaf)" }
}
$log | Out-File (Join-Path $PSScriptRoot "build_revK_log.txt") -Encoding utf8
$log
