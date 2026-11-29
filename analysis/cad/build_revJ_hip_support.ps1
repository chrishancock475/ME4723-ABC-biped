# build_revJ_hip_support.ps1 - the outer hip support in the walker assembly (2026-11-28, user: "add the hip support parts
# to the assembly").
#  Assembly "walker assy revJ hip support.SLDASM" = copy of "walker assy revJ.SLDASM" (rev J is not changed), with
#   - both thighs 104-C replaced by 104-D (pivot boss on the outer face at the hip axis),
#   - both legs moved -ThighOut mm (default 2) outward along the hip axis: on the robot the thigh sits on its horn 2 mm
#     further from the midline than in the team's model (user, 2026-11-28). The mated thigh's face mate to the hip servo
#     becomes a distance mate; the knee servo and shin follow by their mates, the other leg by its mirror; the horns,
#     screws and nuts on the legs are moved with them,
#   - support body 106-A on the left hip (assembly +X) and 107-A on the right hip, on the hip servo's tabs,
#   - outer leg 108-B on each side (108-A with -ThighOut 0): ring on the thigh's boss, tongue on the body's arch,
#   - the 4 hip-servo tab screws M2 x 10 (206) taken out and 4 x M2 x 12 (new hardware part 211-A) put in, heads on the
#     support body's foot plate (5 mm outside the wall),
#   - 4 x M2 x 8 (205) from the top through each tongue into the arch.
#  KNEE SUPPORT (2026-11-28, user: "add the knee support parts to the assembly, and move the shin joint in 2 mm the same way
#  you did for the hips"; -NoKnee leaves it out):
#   - both shins 105-C replaced by 105-E (pivot boss on the inboard face at the knee axis),
#   - both shins moved -ShinIn mm (default 2) toward the midline, away from their knee servos: the mated shin's face mate to
#     the knee servo ("Coincident22") becomes a distance mate, the other shin follows by its mirror, the horns, screws and
#     nuts on the shins are moved with them,
#   - knee support body 109-B on the left thigh's inboard face and 110-B on the right one, on the knee servo's tabs,
#   - a 108-B on each knee as the inner leg: ring on the shin's boss, tongue on the front of the body's arch,
#   - the 4 knee-servo tab screws M2 x 10 (206) taken out and M2 x 12 (211) put in the same place, their nuts moved 3 mm
#     inboard onto the foot plates; 4 x M2 x 8 (205) from the front through the tongues.
#  Knee coordinates: a = inboard from the thigh's inboard face, v = up along the thigh from the knee axis, w = forward.
#  CONSTRAINTS (2026-11-28, user: "make sure all the parts are constrained properly"): every part that was only placed by
#  its position (all the hardware of rev J and everything added here) gets a LOCK mate to the body it rides on: the
#  chassis, its side's thigh or its side's shin. The chassis is fixed. What stays free are the robot's own joints (each
#  hip and knee angle; the left leg follows the right one through the team's mirror), so a leg can still be posed and
#  takes its supports and screws along.
#  The parts are TRIAL PARTS (PART_REGISTER.md): rev J with 104-C stays the current assembly.
#  Hip coordinates (mm), as build_hip_support.ps1: x out from the robot's midline, y up from the hip axis, z forward.
#  Part frames (build_hip_support.ps1): bodies X = y, Y = 46 - x, left Z = z, right Z = -z; outer leg X = y, Y = x - 74,
#   Z = -z on the left (turned half round about the vertical on the right, the part is the same on both sides).
#  The script takes over a running SolidWorks: it stops if a document there has unsaved changes (its own output file is
#  the exception: that one is rebuilt from rev J anyway), closes the others, and
#  at the end leaves the new assembly open and visible (-Quit closes SolidWorks instead).
param([double]$ThighOut = 2.0, [double]$ShinIn = 2.0, [switch]$NoKnee, [switch]$Quit)
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$hsa = @"
public static class HSA {
  static SldWorks App { get { return SwTools.App; } }
  static Component2 Find(ModelDoc2 doc, string name) {
    foreach (object o in (object[])((AssemblyDoc)doc).GetComponents(true)) { Component2 c = (Component2)o; if (c.Name2 == name) return c; }
    return null;
  }
  public static string[] Names(ModelDoc2 doc) {
    var l = new List<string>(); foreach (object o in (object[])((AssemblyDoc)doc).GetComponents(true)) l.Add(((Component2)o).Name2); l.Sort(); return l.ToArray();
  }
  // rotation (9, row-major: asm = local * R + t) then translation (mm)
  public static double[] Tf(ModelDoc2 doc, string name) {
    Component2 c = Find(doc, name); if (c == null) return null;
    double[] t = (double[])c.Transform2.ArrayData; double[] r = new double[12]; Array.Copy(t, r, 12);
    for (int i = 9; i < 12; i++) r[i] *= 1000; return r;
  }
  // component box in assembly coordinates (mm): x0 y0 z0 x1 y1 z1
  public static double[] Box(ModelDoc2 doc, string name) {
    Component2 c = Find(doc, name); if (c == null) return null;
    double[] b = (double[])c.GetBox(false, false); double[] r = new double[6];
    for (int i = 0; i < 6; i++) r[i] = b[i] * 1000; return r;
  }
  public static string ReplaceAll(ModelDoc2 asmDoc, string compName, string newPath) {
    Component2 c = Find(asmDoc, compName); if (c == null) return "replace: " + compName + " not found";
    asmDoc.ClearSelection2(true); c.Select4(false, null, false);
    bool ok = ((AssemblyDoc)asmDoc).ReplaceComponents2(newPath, "", true, 0, true);
    return "replace all " + compName + " -> " + System.IO.Path.GetFileName(newPath) + ": " + ok;
  }
  public static string Delete(ModelDoc2 doc, string name) {
    Component2 c = Find(doc, name); if (c == null) return "delete: " + name + " not found";
    doc.ClearSelection2(true); c.Select4(false, null, false);
    bool ok = doc.Extension.DeleteSelection2(0);
    return "deleted " + name + ": " + ok + (Find(doc, name) == null ? "" : " BUT IT IS STILL THERE");
  }
  // documents open in this SolidWorks, and how many of them have unsaved changes
  public static string OpenDocs(string ownTitle, out int dirty) {
    dirty = 0; object ds = App.GetDocuments(); if (ds == null) return "open documents: 0";
    object[] a = (object[])ds; var sb = new System.Text.StringBuilder("open documents: " + a.Length);
    foreach (object o in a) { ModelDoc2 d = (ModelDoc2)o; bool f = d.GetSaveFlag(); bool own = d.GetTitle().StartsWith(ownTitle);
      if (f && !own) dirty++;
      if (f) sb.Append("\n  " + d.GetTitle() + (own ? "  unsaved changes, but it is this script's own output (rebuilt from rev J)" : "  UNSAVED CHANGES")); }
    return sb.ToString();
  }
  // The mated thigh's servo-side face is coincident with the hip servo's output face (mate "Coincident21"). Replace that
  // by a distance mate so the thigh stands 'dist' further from the midline; the right side of the two is found by trying.
  // outward = false: the link is moved 'dist' TOWARD the midline instead (the shin, away from its knee servo).
  public static string MoveThighOut(ModelDoc2 doc, string mateName, string thighName, double dist, double midX, bool outward) {
    AssemblyDoc asm = (AssemblyDoc)doc; asm.ResolveAllLightWeightComponents(false); doc.ForceRebuild3(false);
    Feature m = FindMate(doc, mateName); if (m == null) return mateName + ": not found";
    Mate2 mt = (Mate2)m.GetSpecificFeature2(); if (mt.GetMateEntityCount() != 2) return mateName + ": not a two-entity mate";
    object r0 = mt.MateEntity(0).Reference, r1 = mt.MateEntity(1).Reference;
    Component2 c0 = mt.MateEntity(0).ReferenceComponent, c1 = mt.MateEntity(1).ReferenceComponent;
    string who = " [" + (c0 == null ? "?" : c0.Name2) + "] [" + (c1 == null ? "?" : c1.Name2) + "]";
    bool okWho = c0 != null && c1 != null && ((c0.Name2 == thighName && c1.Name2.StartsWith("ServoMotor")) || (c1.Name2 == thighName && c0.Name2.StartsWith("ServoMotor")));
    if (!okWho) return mateName + " does not join " + thighName + " and a servo:" + who + "; nothing changed";
    if (!(r0 is Entity) || !(r1 is Entity)) return mateName + ": its references are not faces; nothing changed";
    Component2 th = Find(doc, thighName); double x0 = ((double[])th.Transform2.ArrayData)[9];
    doc.ClearSelection2(true);
    if (!m.Select2(false, 0) || !doc.Extension.DeleteSelection2(0)) return "delete " + mateName + " failed";
    string tried = "";
    foreach (bool flip in new bool[] { false, true }) {
      doc.ClearSelection2(true);
      if (!((Entity)r0).Select4(false, null) || !((Entity)r1).Select4(true, null)) return mateName + " deleted, but its faces could not be selected again";
      int err; Feature nm = (Feature)asm.AddMate5(5, 2, flip, dist, dist, dist, 1, 1, 0, 0, 0, false, false, 0, out err);   // distance, closest
      doc.ClearSelection2(true);
      if (nm == null) { tried += " flip " + flip + ": AddMate5 failed (" + err + ")"; continue; }
      doc.ForceRebuild3(false);
      double x1 = ((double[])th.Transform2.ArrayData)[9]; double moved = Math.Abs(x1 - midX) - Math.Abs(x0 - midX);
      if (Math.Abs(moved - (outward ? dist : -dist)) < 2e-5) { nm.Name = mateName + " " + (dist * 1000).ToString("0.##") + " mm off its servo";
        return mateName + " (joined" + who + ") replaced by distance mate '" + nm.Name + "' (flip " + flip + "): " + thighName + " moved " + (moved * 1000).ToString("F3") + " mm outward"; }
      tried += " flip " + flip + ": moved " + (moved * 1000).ToString("F3") + " mm";
      nm.Select2(false, 0); doc.Extension.DeleteSelection2(0);
    }
    return mateName + " deleted and NOT replaced:" + tried;
  }
  static Feature FindMate(ModelDoc2 doc, string name) {
    Feature f = (Feature)doc.FirstFeature();
    while (f != null) {
      if (f.GetTypeName2() == "MateGroup") { Feature m = (Feature)f.GetFirstSubFeature(); while (m != null) { if (m.Name == name) return m; m = (Feature)m.GetNextSubFeature(); } }
      f = (Feature)f.GetNextFeature();
    }
    return null;
  }
  // The hip mate "Concentric3" joins the hip servo's spline circle to the edge of the thigh's 6 mm hole on its outer face.
  // 104-D covers that edge with the pivot boss, so the mate loses its reference. Re-make it on the outer end edge of the
  // boss's journal (circle r 6 mm, centre at part (0, -14, 100) mm: the same axis), as fix_revJ_mate.ps1 did for the knee.
  public static string FixHipMate(ModelDoc2 doc, string mateName, string thighName) {
    AssemblyDoc asm = (AssemblyDoc)doc; asm.ResolveAllLightWeightComponents(false); doc.ForceRebuild3(false);
    Feature m = FindMate(doc, mateName); if (m == null) return mateName + ": not found";
    bool w; int code = m.GetErrorCode2(out w); if (code == 0 && !w) return mateName + ": no error, left as it is";
    Mate2 mt = (Mate2)m.GetSpecificFeature2(); object rs = null; string who = "";
    for (int i = 0; i < mt.GetMateEntityCount(); i++) {
      MateEntity2 e = mt.MateEntity(i); Component2 c = e.ReferenceComponent; who += " [" + (c == null ? "?" : c.Name2) + "]";
      if (c != null && c.Name2.StartsWith("ServoMotor")) rs = e.Reference;
    }
    if (rs == null) return mateName + " (code " + code + "): servo reference not found among" + who;
    Component2 th = Find(doc, thighName); if (th == null) return thighName + " not found";
    object bi; object[] bodies = (object[])th.GetBodies3((int)swBodyType_e.swSolidBody, out bi);
    Edge best = null; int n = 0;
    if (bodies != null) foreach (object bo in bodies) foreach (object eo in (object[])((Body2)bo).GetEdges()) {
      Edge ed = (Edge)eo; Curve cv = (Curve)ed.GetCurve(); if (cv == null || !cv.IsCircle()) continue;
      double[] cp = (double[])cv.CircleParams;
      if (Math.Abs(cp[6] - 0.006) < 5e-5 && Math.Abs(cp[0]) < 1e-4 && Math.Abs(cp[1] + 0.014) < 1e-4 && Math.Abs(cp[2] - 0.100) < 1e-4) { best = ed; n++; }
    }
    if (best == null) return mateName + " (code " + code + "): the journal's end edge was not found on " + thighName + "; mate left as it is";
    doc.ClearSelection2(true);
    if (!m.Select2(false, 0)) return "select " + mateName + " failed";
    if (!doc.Extension.DeleteSelection2(0)) return "delete " + mateName + " failed";
    doc.ClearSelection2(true);
    bool s1 = ((Entity)best).Select4(false, null);
    bool s2 = rs is Entity ? ((Entity)rs).Select4(true, null) : (rs is SketchSegment ? ((SketchSegment)rs).Select4(true, null) : false);
    if (!s1 || !s2) return mateName + " deleted, but the new references could not be selected (" + s1 + "/" + s2 + ")";
    int err;
    Feature nm = (Feature)asm.AddMate5(1, 2, false, 0, 0, 0, 1, 1, 0, 0, 0, false, false, 0, out err);   // concentric, closest
    doc.ClearSelection2(true);
    if (nm == null) return mateName + " deleted, AddMate5 failed (error " + err + ")";
    nm.Name = mateName + " hip servo to thigh boss";
    return mateName + " (was code " + code + ", joined" + who + ") replaced by '" + nm.Name + "' on the journal's end edge (" + n + " edge found, AddMate5 result " + err + ")";
  }
  static Face2 FirstFace(Component2 c) {
    object bi; object[] bs = (object[])c.GetBodies3((int)swBodyType_e.swSolidBody, out bi);
    if (bs == null || bs.Length == 0) return null; return (Face2)((Body2)bs[0]).GetFirstFace();
  }
  // "fixed", "mated" (has at least one mate) or "loose" (only placed by its position)
  public static string State(ModelDoc2 doc, string name) {
    Component2 c = Find(doc, name); if (c == null) return "missing";
    if (c.IsFixed()) return "fixed";
    object m = c.GetMates(); return (m != null && ((object[])m).Length > 0) ? "mated" : "loose";
  }
  public static string Fix(ModelDoc2 doc, string name) {
    Component2 c = Find(doc, name); if (c == null) return "fix: " + name + " not found";
    doc.ClearSelection2(true); c.Select4(false, null, false); ((AssemblyDoc)doc).FixComponent(); doc.ClearSelection2(true);
    return "fixed " + name + ": " + c.IsFixed();
  }
  // lock mate: the part keeps its present place and attitude relative to the parent
  public static string LockTo(ModelDoc2 doc, string compName, string parentName) {
    AssemblyDoc asm = (AssemblyDoc)doc; Component2 c = Find(doc, compName), p = Find(doc, parentName);
    if (c == null || p == null) return "lock: " + compName + " or " + parentName + " not found";
    Face2 fc = FirstFace(c), fp = FirstFace(p); if (fc == null || fp == null) return "lock: no face on " + compName + " or " + parentName;
    doc.ClearSelection2(true);
    if (!((Entity)fc).Select4(false, null) || !((Entity)fp).Select4(true, null)) return "lock: could not select faces of " + compName + " / " + parentName;
    int err; Feature m = (Feature)asm.AddMate5((int)swMateType_e.swMateLOCK, (int)swMateAlign_e.swMateAlignCLOSEST, false, 0, 0, 0, 1, 1, 0, 0, 0, false, false, 0, out err);
    doc.ClearSelection2(true);
    if (m == null) return "lock FAILED " + compName + " -> " + parentName + " (error " + err + ")";
    m.Name = "Lock " + compName; return "ok";
  }
  public static void Rebuild(ModelDoc2 doc) { doc.ForceRebuild3(false); }
  public static void Show(ModelDoc2 doc) {
    doc.ShowNamedView2("*Isometric", -1); doc.ViewZoomtofit2();
    App.Visible = true; App.UserControl = true;
  }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '') + "`n" + $hsa) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
function mm([double[]]$v) { ,[double[]]($v | ForEach-Object { $_ / 1000.0 }) }
function L2A($tf, [double[]]$l) { ,[double[]]@(0..2 | ForEach-Object { $l[0] * $tf[$_] + $l[1] * $tf[3 + $_] + $l[2] * $tf[6 + $_] + $tf[9 + $_] }) }
$log = @("build_revJ_hip_support $(Get-Date -Format s)")
$asmJ = Join-Path $np "walker assy revJ.SLDASM"; $asmH = Join-Path $np "walker assy revJ hip support.SLDASM"
$p104 = Join-Path $np "104-D thigh linkage hip boss.SLDPRT"; $p106 = Join-Path $np "106-A hip support body left.SLDPRT"
$legRev = if ($ThighOut -eq 2.0) { "B" } elseif ($ThighOut -eq 0.0) { "A" } else { throw "no outer leg 108 rev for a thigh $ThighOut mm out (A: 0, B: 2)" }
$p107 = Join-Path $np "107-A hip support body right.SLDPRT"; $p108 = Join-Path $np "108-$legRev hip support outer leg.SLDPRT"
$p205 = Join-Path $np "205-A M2x8 pan head screw.SLDPRT"; $p211 = Join-Path $np "211-A M2x12 pan head screw.SLDPRT"
$p105 = Join-Path $np "105-E shin and foot knee boss relieved.SLDPRT"; $p109 = Join-Path $np "109-B knee support body left.SLDPRT"
$p110 = Join-Path $np "110-B knee support body right.SLDPRT"; $p108B = Join-Path $np "108-B hip support outer leg.SLDPRT"
$need = @($asmJ, $p104, $p106, $p107, $p108, $p205); if (-not $NoKnee) { $need += @($p105, $p109, $p110, $p108B) }
foreach ($f in $need) { if (-not (Test-Path $f)) { throw "missing $f" } }

# design numbers (hip coordinates, mm; build_hip_support.ps1)
$xWall = 46.0; $footT = 5.0; $archEnd = 62.0; $xOut = 74.0 + $ThighOut; $tongTop = 30.5; $jointX = @(53.5, 59.0)
$log += "thigh $ThighOut mm further out than the model; outer leg 108-$legRev (outside face at x $xOut)"
$show = $false; $saved = $false; $copied = $false; $a = $null
$log += [SwTools]::Connect($false)
try {
  $dirty = 0; $log += [HSA]::OpenDocs("walker assy revJ hip support", [ref]$dirty)
  if ($dirty -gt 0) { throw "a document open in SolidWorks has unsaved changes: nothing was closed or built" }
  [SwTools]::CloseAll()

  # ---------------- 1. hardware part 211-A M2 x 12 pan head screw (as 206: head on Y 0..+1.6, shank on Y 0..-12)
  if (Test-Path $p211) { Remove-Item $p211 -Force }                      # this script's own output
  $log += [SwBuild]::NewPartFile($p211); $d = [SwTools]::OpenEditable($p211)
  $log += [SwBuild]::CirclesTop($d, (mm @(0, 0, 2.0)), 0.0016, $false, "Head")
  $log += [SwBuild]::CirclesTop($d, (mm @(0, 0, 1.0)), 0.012, $true, "Shank")
  $log += [SwBuild]::SetAbs($d)
  $rep = [SwBuild]::Report($d); $log += "211-A M2x12 pan head screw: $rep (expected volume 0.058 cm3, box y -12..1.6)"
  if ($rep -notmatch 'y\[-12\.0,1\.6\]') { throw "211-A has the wrong box: $rep" }
  $log += [SwBuild]::Save($d); [SwTools]::CloseAll()

  # ---------------- 2. the assembly copy
  Copy-Item $asmJ $asmH -Force; $copied = $true
  $a = [SwTools]::OpenEditable($asmH)
  if ($null -eq $a) { throw "could not open $asmH" }
  $n0 = [HSA]::Names($a); $log += "components in the copy of rev J: $($n0.Count)"
  $thC = @($n0 | Where-Object { $_ -like "104-C*" }); if ($thC.Count -ne 2) { throw "expected two 104-C thighs, found $($thC.Count)" }
  $tfOld = @{}; foreach ($n in $thC) { $tfOld[($n -replace '.*-', '')] = [HSA]::Tf($a, $n) }
  $log += [HSA]::ReplaceAll($a, $thC[0], $p104)
  if (-not $NoKnee) {
    $shC = @($n0 | Where-Object { $_ -like "105-C*" }); if ($shC.Count -ne 2) { throw "expected two 105-C shins, found $($shC.Count)" }
    $tfS = @{}; foreach ($n in $shC) { $tfS[($n -replace '.*-', '')] = [HSA]::Tf($a, $n) }
    $log += [HSA]::ReplaceAll($a, $shC[0], $p105)
  }
  $names = [HSA]::Names($a)
  $sh = @($names | Where-Object { $_ -like "105-*" })
  if (-not $NoKnee) {
    if (@($sh | Where-Object { $_ -like "105-E*" }).Count -ne 2) { throw "shins 105-E not found after the replace: $($sh -join ', ')" }
    foreach ($n in $sh) {
      $t1 = [HSA]::Tf($a, $n); $t0 = $tfS[($n -replace '.*-', '')]
      $dv = if ($t0) { (0..11 | ForEach-Object { [Math]::Abs($t1[$_] - $t0[$_]) } | Measure-Object -Maximum).Maximum } else { -1 }
      $log += "$n : moved by the replace $('{0:F4}' -f $dv)"
      if ($dv -gt 0.01) { throw "$n moved in the replace" }
    }
  }
  $th = @($names | Where-Object { $_ -like "104-D*" }); $chN = @($names | Where-Object { $_ -like "101-J*" })[0]
  if ($th.Count -ne 2 -or -not $chN) { throw "thighs 104-D or chassis 101-J not found after the replace: $($names -join ', ')" }
  if (@($names | Where-Object { $_ -like "104-C*" }).Count) { throw "a 104-C thigh is still in the assembly" }
  # the thighs must not have moved
  foreach ($n in $th) {
    $t1 = [HSA]::Tf($a, $n); $t0 = $tfOld[($n -replace '.*-', '')]
    $dv = if ($t0) { (0..11 | ForEach-Object { [Math]::Abs($t1[$_] - $t0[$_]) } | Measure-Object -Maximum).Maximum } else { -1 }
    $log += "$n : moved by the replace $('{0:F4}' -f $dv) (largest change of its transform, mm; -1 = no 104-C of that instance number)"
    if ($dv -gt 0.01) { throw "$n moved in the replace" }
  }
  # the hip mate of the mated (right) thigh lost its edge under the new boss: put it on the boss
  $tfBefore = @{}; foreach ($n in $th) { $tfBefore[$n] = [HSA]::Tf($a, $n) }
  $mated = @($th | Where-Object { $_ -like "*-1" })[0]
  $log += [HSA]::FixHipMate($a, "Concentric3", $mated)
  foreach ($n in $th) {
    $t1 = [HSA]::Tf($a, $n); $dv = (0..11 | ForEach-Object { [Math]::Abs($t1[$_] - $tfBefore[$n][$_]) } | Measure-Object -Maximum).Maximum
    $log += "$n : moved by the new hip mate $('{0:F4}' -f $dv) mm"
    if ($dv -gt 0.01) { throw "$n moved when the hip mate was re-made" }
  }

  # ---------------- 2b. both legs $ThighOut mm outward
  $tc = [HSA]::Tf($a, $chN); $mid = $tc[9]
  if ($ThighOut -ne 0) {
    $hub0 = L2A ([HSA]::Tf($a, $th[0])) @(0, 0, 100)
    # hardware on the legs = every horn, horn screw, M2 screw and nut except the hip-servo tab screws and nuts on the walls
    # (those are at the hip axis height, less than 49.5 mm from the midline)
    $legHw = @()
    foreach ($n in @($names | Where-Object { $_ -match '^(204|205|206|209|210)-A' })) {
      $t = [HSA]::Tf($a, $n)
      if ([Math]::Abs($t[10] - $hub0[1]) -lt 0.5 -and [Math]::Abs($t[9] - $mid) -lt 49.5) { continue }
      $legHw += ,@($n, $t)
    }
    $linked = @($names | Where-Object { $_ -like "105-*" -or $_ -like "ServoMotor*" })
    $before = @{}; foreach ($n in ($th + $linked)) { $before[$n] = [HSA]::Tf($a, $n) }
    $r = [HSA]::MoveThighOut($a, "Coincident21", $mated, $ThighOut / 1000, $mid / 1000, $true); $log += $r
    if ($r -notmatch 'moved .* outward') { throw "the thigh was not moved out" }
    foreach ($n in ($th + $linked)) {
      $t1 = [HSA]::Tf($a, $n); $dx = [Math]::Abs($t1[9] - $mid) - [Math]::Abs($before[$n][9] - $mid)
      $rest = ((0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11) | ForEach-Object { [Math]::Abs($t1[$_] - $before[$n][$_]) } | Measure-Object -Maximum).Maximum
      $log += "  {0,-34} moved {1:F3} mm outward (anything else changed by {2:F4})" -f $n, $dx, $rest
    }
    foreach ($n in $th) { $t1 = [HSA]::Tf($a, $n); if ([Math]::Abs(([Math]::Abs($t1[9] - $mid) - [Math]::Abs($before[$n][9] - $mid)) - $ThighOut) -gt 0.01) { throw "$n did not move $ThighOut mm out" } }
    foreach ($h in $legHw) {
      $t = $h[1]; $sg = [Math]::Sign($t[9] - $mid)
      $null = [SwBuild]::Place($a, $h[0], [double[]]$t[0..8], ($t[9] + $sg * $ThighOut) / 1000, $t[10] / 1000, $t[11] / 1000)
    }
    $log += "leg hardware moved $ThighOut mm outward with the legs: $($legHw.Count) components (" + ((($legHw | ForEach-Object { ($_[0] -split '-')[0] } | Group-Object | ForEach-Object { "$($_.Name) x$($_.Count)" }) -join ', ')) + ")"
  }

  # ---------------- 2c. both shins $ShinIn mm toward the midline (away from their knee servos)
  if (-not $NoKnee -and $ShinIn -ne 0) {
    $kneeY = (L2A ([HSA]::Tf($a, $th[0])) @(0, 0, 0))[1]
    # hardware on the shins: the knee horns, their centre screws and the M2 screws / nuts through the horn arms. They are at
    # the knee axis height or 13.5 mm above / below it (the thigh's knee-servo tab screws are 9.1 below and 19.9 above).
    $shHw = @()
    foreach ($n in @($names | Where-Object { $_ -match '^(204|205|209|210)-A' })) {
      $t = [HSA]::Tf($a, $n); $dy = [Math]::Abs($t[10] - $kneeY)
      if ($dy -lt 0.8 -or [Math]::Abs($dy - 13.5) -lt 0.8) { $shHw += ,@($n, $t) }
    }
    if ($shHw.Count -ne 12) { throw "expected 12 hardware components on the shins (2 horns, 2 horn screws, 4 M2x8, 4 nuts), found $($shHw.Count): $(($shHw | ForEach-Object { $_[0] }) -join ', ')" }
    $shM = @($sh | Where-Object { $_ -like "*-1" })[0]
    $before = @{}; foreach ($n in ($sh + $th)) { $before[$n] = [HSA]::Tf($a, $n) }
    $r = [HSA]::MoveThighOut($a, "Coincident22", $shM, $ShinIn / 1000, $mid / 1000, $false); $log += $r
    if ($r -notmatch 'moved .* outward') { throw "the shin was not moved in" }
    foreach ($n in ($sh + $th)) {
      $t1 = [HSA]::Tf($a, $n); $dx = [Math]::Abs($t1[9] - $mid) - [Math]::Abs($before[$n][9] - $mid)
      $rest = ((0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11) | ForEach-Object { [Math]::Abs($t1[$_] - $before[$n][$_]) } | Measure-Object -Maximum).Maximum
      $log += "  {0,-34} moved {1:F3} mm outward (anything else changed by {2:F4})" -f $n, $dx, $rest
      $want = if ($n -like "105-*") { -$ShinIn } else { 0.0 }
      if ([Math]::Abs($dx - $want) -gt 0.01) { throw "$n moved $dx mm outward, expected $want" }
    }
    foreach ($h in $shHw) {
      $t = $h[1]; $sg = [Math]::Sign($t[9] - $mid)
      $null = [SwBuild]::Place($a, $h[0], [double[]]$t[0..8], ($t[9] - $sg * $ShinIn) / 1000, $t[10] / 1000, $t[11] / 1000)
    }
    $log += "shin hardware moved $ShinIn mm toward the midline with the shins: $($shHw.Count) components (" + ((($shHw | ForEach-Object { ($_[0] -split '-')[0] } | Group-Object | ForEach-Object { "$($_.Name) x$($_.Count)" }) -join ', ')) + ")"
  }

  # ---------------- 3. hip reference: midline from the chassis, hip axis from the thigh hubs (thigh local 0, y, 100)
  $side = @{}                                                            # +1 = assembly +X (left), -1 = right
  $hubs = @(); foreach ($n in $th) { $tf = [HSA]::Tf($a, $n); $h = L2A $tf @(0, 0, 100); $hubs += ,$h; $side[$n] = [Math]::Sign($h[0] - $mid) }
  $HY = ($hubs[0][1] + $hubs[1][1]) / 2; $HZ = ($hubs[0][2] + $hubs[1][2]) / 2
  $cw = L2A $tc @(0, 28.1, 0)
  $log += "midline X $('{0:F2}' -f $mid) (chassis); hip axis Y $('{0:F2}' -f $HY), Z $('{0:F2}' -f $HZ) (thigh hubs; they differ by $('{0:F3}' -f [Math]::Abs($hubs[0][1] - $hubs[1][1])) / $('{0:F3}' -f [Math]::Abs($hubs[0][2] - $hubs[1][2])) mm; chassis tab-hole line Y $('{0:F2}' -f $cw[1]), chassis origin Z $('{0:F2}' -f $cw[2]))"
  foreach ($i in 0, 1) { $log += "$($th[$i]): outer face $('{0:F2}' -f [Math]::Abs($hubs[$i][0] - $mid)) mm from the midline (model 60, expected $(60 + $ThighOut)), side $($side[$th[$i]])" }
  if ($side[$th[0]] * $side[$th[1]] -ne -1) { throw "the two thighs are not on opposite sides" }
  function hipBox([string]$n, [int]$s) {                                  # component box in hip coordinates
    $b = [HSA]::Box($a, $n); $x = @(($s * ($b[0] - $mid)), ($s * ($b[3] - $mid))) | Sort-Object
    ,[double[]]@($x[0], $x[1], ($b[1] - $HY), ($b[4] - $HY), ($b[2] - $HZ), ($b[5] - $HZ))
  }
  function boxText($b) { "x {0:F2}..{1:F2}  y {2:F2}..{3:F2}  z {4:F2}..{5:F2}" -f $b[0], $b[1], $b[2], $b[3], $b[4], $b[5] }
  $bad = @()
  function check([string]$n, [int]$s, [double[]]$exp, [double]$tol) {
    $b = hipBox $n $s; $worst = (0..5 | ForEach-Object { [Math]::Abs($b[$_] - $exp[$_]) } | Measure-Object -Maximum).Maximum
    $ok = $worst -le $tol; if (-not $ok) { $script:bad += $n }
    "  box of {0,-36} {1} | expected {2} | off by {3:F2} mm {4}" -f $n, (boxText $b), (boxText $exp), $worst, $(if ($ok) { "ok" } else { "WRONG" })
  }
  function Put([string]$path, [double[]]$rot, [double[]]$p, [string]$what) {
    $r = [SwBuild]::Add($a, $path, ($p[0] + 60) / 1000, $p[1] / 1000, $p[2] / 1000)
    if ($r -notmatch '^added (.*)$') { throw "ADD FAILED ($what): $r" }
    $n = $Matches[1]; $null = [SwBuild]::Place($a, $n, $rot, $p[0] / 1000, $p[1] / 1000, $p[2] / 1000)
    $script:log += "{0,-40} {1,-40} at ({2:F2}, {3:F2}, {4:F2})" -f $n, $what, $p[0], $p[1], $p[2]
    $n
  }

  # ---------------- 4. the 4 hip-servo tab screws M2 x 10 come out; M2 x 12 go in 3 mm further out (same holes)
  $old = @()
  foreach ($n in @($names | Where-Object { $_ -like "206-A*" })) {
    $t = [HSA]::Tf($a, $n)
    if ([Math]::Abs([Math]::Abs($t[9] - $mid) - 48) -lt 0.3 -and [Math]::Abs($t[10] - $HY) -lt 0.3) { $old += ,@($n, $t[9], $t[10], $t[11]) }
  }
  if ($old.Count -ne 4) { throw "expected 4 hip-servo tab screws 206 at 48 mm from the midline, found $($old.Count)" }
  $scr = @{ 1 = [double[]]@(0, -1, 0, 1, 0, 0, 0, 0, 1); -1 = [double[]]@(0, 1, 0, -1, 0, 0, 0, 0, 1) }   # shank toward the midline, by side
  foreach ($o in $old) {
    $s = [Math]::Sign($o[1] - $mid); $log += [HSA]::Delete($a, $o[0])
    $rot = $scr[[int]$s]
    $n = Put $p211 $rot ([double[]]@(($mid + $s * ($xWall + $footT)), $o[2], $o[3])) "hip tab M2x12, side $s, z $('{0:F2}' -f ($o[3] - $HZ))"
    $log += check $n $s @(39.0, 52.6, -2.0, 2.0, ($o[3] - $HZ - 2), ($o[3] - $HZ + 2)) 0.15
  }

  # ---------------- 5. support bodies and outer legs (rows = where the part's X, Y, Z axes point in the assembly)
  $rBody = @{ 1 = [double[]]@(0, 1, 0, -1, 0, 0, 0, 0, 1); -1 = [double[]]@(0, 1, 0, 1, 0, 0, 0, 0, -1) }
  $rLeg  = @{ 1 = [double[]]@(0, 1, 0, 1, 0, 0, 0, 0, -1); -1 = [double[]]@(0, 1, 0, -1, 0, 0, 0, 0, 1) }
  $down  = [double[]]@(1, 0, 0, 0, 1, 0, 0, 0, 1)                         # screw: head up, shank down
  foreach ($s in 1, -1) {
    $sn = if ($s -gt 0) { "left" } else { "right" }
    $pBody = if ($s -gt 0) { $p106 } else { $p107 }; $rotB = $rBody[$s]; $rotL = $rLeg[$s]
    $n = Put $pBody $rotB ([double[]]@(($mid + $s * $xWall), $HY, $HZ)) "support body, $sn hip"
    $log += check $n $s @($xWall, $archEnd, -8.0, 27.5, -24.5, 14.0) 0.25
    $n = Put $p108 $rotL ([double[]]@(($mid + $s * $xOut), $HY, $HZ)) "outer leg, $sn hip"
    $log += check $n $s @($xWall, $xOut, -9.5, $tongTop, -13.44, 13.44) 0.25
    foreach ($x in $jointX) {
      $n = Put $p205 $down ([double[]]@(($mid + $s * $x), ($HY + $tongTop), $HZ)) "outer leg M2x8 from the top, $sn, x $x"
      $log += check $n $s @(($x - 2), ($x + 2), ($tongTop - 8), ($tongTop + 1.6), -2.0, 2.0) 0.15
    }
  }
  # the thigh's boss must sit in the ring: journal to x 74, flange from x 60
  foreach ($n in $th) { $b = hipBox $n $side[$n]; $log += "  box of $n : $(boxText $b) (boss end expected at x $('{0:F2}' -f $xOut), servo side at x $(55 + $ThighOut))" ; if ([Math]::Abs($b[1] - $xOut) -gt 0.25) { $bad += $n } }

  # ---------------- 6. knee supports
  if (-not $NoKnee) {
    function near($t, [double[]]$p) { if ($null -eq $t) { return $false }; ([Math]::Abs($t[9] - $p[0]) + [Math]::Abs($t[10] - $p[1]) + [Math]::Abs($t[11] - $p[2])) -lt 0.4 }
    # component box in knee coordinates: x from the midline, then the assembly's up and forward from the knee axis (the thigh
    # is 1.6 deg off the vertical in this pose, so up / forward are checked to 1.6 mm only)
    function checkK([string]$n, [int]$s, [double[]]$kp, [double[]]$exp) {
      $b = [HSA]::Box($a, $n); $x = @(($s * ($b[0] - $mid)), ($s * ($b[3] - $mid))) | Sort-Object
      $k = [double[]]@($x[0], $x[1], ($b[1] - $kp[1]), ($b[4] - $kp[1]), ($b[2] - $kp[2]), ($b[5] - $kp[2]))
      $wx = [Math]::Max([Math]::Abs($k[0] - $exp[0]), [Math]::Abs($k[1] - $exp[1]))
      $wo = (2..5 | ForEach-Object { [Math]::Abs($k[$_] - $exp[$_]) } | Measure-Object -Maximum).Maximum
      $ok = $wx -le 0.25 -and $wo -le 1.6; if (-not $ok) { $script:bad += $n }
      "  box of {0,-36} {1} | expected {2} | off by {3:F2} sideways, {4:F2} up / forward {5}" -f $n, (boxText $k), (boxText $exp), $wx, $wo, $(if ($ok) { "ok" } else { "WRONG" })
    }
    foreach ($tn in $th) {
      $tf = [HSA]::Tf($a, $tn); $s = [int]$side[$tn]; $sn = if ($s -gt 0) { "left" } else { "right" }
      $kp = L2A $tf @(0, 0, 0)                                              # knee axis point on the thigh's outer face
      $vh = [double[]]@($tf[6], $tf[7], $tf[8]); $wh = [double[]]@(0.0, (-$vh[2]), $vh[1])   # up the thigh; forward
      $xf = 55.0 + $ThighOut                                              # the thigh's inboard face, from the midline
      # tab screws M2 x 10 -> M2 x 12 in the same place; their nuts from the tab (thigh Y 7) onto the foot plate (Y 10)
      foreach ($z in -9.1, 19.9) {
        $nowNames = [HSA]::Names($a)                                        # fresh each time: a screw is deleted below
        $ps = L2A $tf @(0, 0, $z); $pn = L2A $tf @(0, 7, $z); $pn2 = L2A $tf @(0, 10, $z)
        $scr6 = @($nowNames | Where-Object { $_ -like "206-A*" } | Where-Object { near ([HSA]::Tf($a, $_)) $ps })
        $nut = @($nowNames | Where-Object { $_ -like "204-A*" } | Where-Object { near ([HSA]::Tf($a, $_)) $pn })
        if ($scr6.Count -ne 1 -or $nut.Count -ne 1) { throw "knee tab screw / nut not found on $tn at z $z ($($scr6.Count) / $($nut.Count))" }
        $t6 = [HSA]::Tf($a, $scr6[0]); $log += [HSA]::Delete($a, $scr6[0])
        $null = Put $p211 ([double[]]$t6[0..8]) ([double[]]@($t6[9], $t6[10], $t6[11])) "knee tab M2x12, $sn, z $z"
        $tn4 = [HSA]::Tf($a, $nut[0]); $null = [SwBuild]::Place($a, $nut[0], [double[]]$tn4[0..8], $pn2[0] / 1000, $pn2[1] / 1000, $pn2[2] / 1000)
        $log += "{0,-40} knee tab nut moved onto the foot plate, {1}, z {2}" -f $nut[0], $sn, $z
      }
      $rotB = [double[]]@($wh[0], $wh[1], $wh[2], $s, 0, 0, ($s * $vh[0]), ($s * $vh[1]), ($s * $vh[2]))
      $rotL = [double[]]@($wh[0], $wh[1], $wh[2], (-$s), 0, 0, (-$s * $vh[0]), (-$s * $vh[1]), (-$s * $vh[2]))
      $rotS = [double[]]@(1, 0, 0, $wh[0], $wh[1], $wh[2], (-$vh[0]), (-$vh[1]), (-$vh[2]))   # screw: head forward, shank backward
      $pB = if ($s -gt 0) { $p109 } else { $p110 }
      $n = Put $pB $rotB ([double[]]@(($mid + $s * $xf), $kp[1], $kp[2])) "knee support body, $sn knee"
      $log += checkK $n $s $kp @(($xf - 16), $xf, -14.0, 24.5, -8.0, 27.5)
      $n = Put $p108B $rotL ([double[]]@(($mid + $s * ($xf - 30)), $kp[1], $kp[2])) "inner leg, $sn knee"
      $log += checkK $n $s $kp @(($xf - 30), $xf, -13.44, 13.44, -9.5, 30.5)
      foreach ($aa in 7.5, 13.0) {
        $n = Put $p205 $rotS ([double[]]@(($mid + $s * ($xf - $aa)), ($kp[1] + 30.5 * $wh[1]), ($kp[2] + 30.5 * $wh[2]))) "inner leg M2x8 from the front, $sn, $aa mm from the thigh"
        $log += checkK $n $s $kp @(($xf - $aa - 2), ($xf - $aa + 2), -2.0, 2.0, 22.5, 32.1)
      }
    }
    foreach ($n in $sh) { $t = [HSA]::Tf($a, $n); $log += "  $n : inboard face $('{0:F2}' -f [Math]::Abs($t[9] - $mid)) mm from the midline (expected $(41 + $ThighOut - $ShinIn): 16 mm from the thigh's inboard face)" }
  }

  # ---------------- 7. constraints: every part that is only placed by its position is locked to the body it rides on
  $allN = [HSA]::Names($a)
  $log += "chassis $chN is " + [HSA]::State($a, $chN)
  if ([HSA]::State($a, $chN) -eq "loose") { $log += [HSA]::Fix($a, $chN) }
  $thBy = @{}; foreach ($n in $th) { $thBy[[int]$side[$n]] = $n }
  $shBy = @{}; foreach ($n in $sh) { $shBy[[int][Math]::Sign(([HSA]::Tf($a, $n))[9] - $mid)] = $n }
  $kneeDrop = -45.0                                                       # below this (mm under the hip axis) a part belongs to a leg
  $tf0 = @{}; foreach ($n in $allN) { $tf0[$n] = [HSA]::Tf($a, $n) }
  $nLock = @{}; $kept = @{}; $fails = @()
  foreach ($n in $allN) {
    if ($n -match '^(101-J|104-|105-|ServoMotor)') { continue }           # chassis, links and servos: held by the team's mates
    $st = [HSA]::State($a, $n)
    if ($st -ne "loose") { $kept[$st] = 1 + [int]$kept[$st]; continue }
    $t = $tf0[$n]; $x = $t[9] - $mid; $y = $t[10] - $HY; $z = $t[11] - $HZ; $s = [int][Math]::Sign($x); if ($s -eq 0) { $s = 1 }
    if ($n -match '^(102|103|106|107|201|202|203|207|208|Arduino|XT30)') { $par = $chN }
    elseif ($n -match '^(109|110)') { $par = $thBy[$s] }
    elseif ($n -match '^108') { $par = if ($y -gt $kneeDrop) { $chN } else { $thBy[$s] } }
    elseif ($y -gt $kneeDrop) { $par = if ($y -gt 20 -or [Math]::Abs($x) -lt 54) { $chN } else { $thBy[$s] } }   # hip: tongue / tab screws on the torso, horn parts on the thigh
    elseif ($z -gt 15 -or [Math]::Abs($x) -gt 49.5) { $par = $thBy[$s] }                                            # knee: tongue / tab screws and nuts on the thigh
    else { $par = $shBy[$s] }                                                                                      # knee: the horn and its screws on the shin
    $r = [HSA]::LockTo($a, $n, $par)
    if ($r -eq "ok") { $k = ($par -split ' ')[0] + $(if ($par -match '-(\d+)$') { "-" + $Matches[1] } else { "" }); $nLock[$k] = 1 + [int]$nLock[$k] } else { $fails += $r }
  }
  [HSA]::Rebuild($a)
  $log += "lock mates added: " + (($nLock.Keys | Sort-Object | ForEach-Object { "$($nLock[$_]) to $_" }) -join ', ') + "; parts that already had mates or were fixed: " + (($kept.Keys | ForEach-Object { "$($kept[$_]) $_" }) -join ', ')
  if ($fails.Count) { $log += $fails; $bad += "lock mates" }
  $mv = 0.0; foreach ($n in $allN) { $t1 = [HSA]::Tf($a, $n); $d = (0..11 | ForEach-Object { [Math]::Abs($t1[$_] - $tf0[$n][$_]) } | Measure-Object -Maximum).Maximum; if ($d -gt $mv) { $mv = $d } }
  $log += "largest change of any component's place by the lock mates: $('{0:F4}' -f $mv) (mm or direction cosine)"
  if ($mv -gt 0.01) { $bad += "parts moved by the lock mates" }
  $left = @($allN | Where-Object { $_ -notmatch '^(101-J|104-|105-|ServoMotor)' } | Where-Object { [HSA]::State($a, $_) -eq "loose" })
  $log += "parts still only placed by their position: $($left.Count) $($left -join ', ')"
  if ($left.Count) { $bad += "loose parts" }
  $log += "links and servos: " + ((@($allN | Where-Object { $_ -match '^(104-|105-|ServoMotor)' }) | ForEach-Object { "$_ " + [HSA]::State($a, $_) }) -join '; ')

  $names2 = [HSA]::Names($a)
  $cnt = { param($pat) @($names2 | Where-Object { $_ -like $pat }).Count }
  $log += "components now: $($names2.Count) (rev J $($n0.Count)): 104-D x$(& $cnt '104-D*'), 105-E x$(& $cnt '105-E*'), 109-B x$(& $cnt '109-B*'), 110-B x$(& $cnt '110-B*'), 108-B x$(& $cnt '108-B*'), 106-A x$(& $cnt '106-A*'), 107-A x$(& $cnt '107-A*'), 108-A x$(& $cnt '108-A*'), 205 x$(& $cnt '205-A*'), 206 x$(& $cnt '206-A*'), 211 x$(& $cnt '211-A*'), 204 x$(& $cnt '204-A*')"
  $me = [SwBuild]::MateErrors($a); $log += $me
  if ($me -notmatch 'warnings: 0') { $bad += "mates" }
  $log += [SwBuild]::Interference($a)
  $log += [SwTools]::ExportViews($a, $np, "assembly_revJ_hip_support")
  if ($bad.Count) { throw "check failed for: $($bad -join ', '). The assembly was NOT saved." }
  $log += [SwBuild]::Save($a); $saved = $true
  [SwTools]::CloseAll()
  $show = -not $Quit
} catch { $log += "ERROR: $_ $($_.ScriptStackTrace)" }
finally {
  if ($show) {
    try { $a = [SwTools]::OpenEditable($asmH); [HSA]::Show($a); $log += "left open and visible in SolidWorks: $(Split-Path $asmH -Leaf)" }
    catch { $log += "could not show the assembly: $_"; [SwTools]::Quit() }
  } else { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() }
  # a failed run must not leave a plain copy of rev J under the new name
  # (only if THIS run made that copy: a run that stops before the copy must leave the last good assembly alone)
  if ($copied -and -not $saved -and (Test-Path $asmH)) { Remove-Item $asmH -Force; $log += "removed the unfinished $(Split-Path $asmH -Leaf)" }
}
$log | Out-File (Join-Path $PSScriptRoot "build_revJ_hip_support_log.txt") -Encoding utf8
$log
