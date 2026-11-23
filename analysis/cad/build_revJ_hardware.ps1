# build_revJ_hardware.ps1 - complete the walker assembly with every screw, nut and servo horn (2026-11-23).
# User decisions: M2 screw + nut through each servo horn (horn sits in the link's horn pocket on the servo spline, a hole
# drilled through the horn arm); screw + nut everywhere else too (no self-tapping into printed plastic).
#  New part revs (copies of the labelled rev, old label feature deleted, holes opened, label re-engraved):
#   101-J chassis   = 101-H with the 4 hip-servo tab holes in the side walls 1.6 -> 2.4 (M2 + nut inside the wall)
#                     and the 4 Motor Carrier standoff holes 2.5 -> 2.9 (M2.5 + nut under the floor).
#   104-C thigh     = 104-B with the 2 outer horn holes (13.5 mm from the hip axis) 1.5 -> 2.2 and the 2 knee-servo tab
#                     holes 2.0 -> 2.4.
#   105-C shin      = 105-B with the 2 outer horn holes (13.5 mm from the knee axis) 1.5 -> 2.2.
#  Hardware parts (numbers 201+, rev A; bought parts, not engraved): 201 M3 nut, 202 M3x8 socket head, 203 M3x10 flat head
#   (the existing battery-mount parts, renamed), 204 M2 nut, 205 M2x8 pan, 206 M2x10 pan, 207 M2.5x16 pan, 208 M2.5 nut,
#   209 M2x4 servo horn screw, 210 servo horn (double arm, the pocket's shape, drilled 2.2 at +-13.5 mm).
#  Frames: screws have the head on Y 0..+k and the shank on Y 0..-L (origin = under the head); nuts sit on Y 0..m
#   (origin = bearing face); the horn has its servo-side face at Y 0 and the hub on Y 0..3.
#  Assembly "walker assy revJ.SLDASM" = copy of rev G (rev G is not changed).
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$hw = @"
public static class HW {
  static SldWorks App { get { return SwTools.App; } }
  static bool Sketch(ModelDoc2 doc, string plane) {
    doc.ClearSelection2(true);
    if (!doc.Extension.SelectByID2(plane, "PLANE", 0, 0, 0, false, 0, null, 0)) return false;
    doc.SketchManager.InsertSketch(true); doc.SketchManager.AddToDB = true; return true;
  }
  static void Drop(ModelDoc2 doc) {
    if (doc.SketchManager.ActiveSketch != null) doc.SketchManager.InsertSketch(true);
    Feature last = (Feature)doc.FeatureByPositionReverse(0);
    if (last != null && last.GetTypeName2() == "ProfileFeature") { doc.ClearSelection2(true); last.Select2(false, 0); doc.Extension.DeleteSelection2(0); }
    doc.ClearSelection2(true);
  }
  static double[] FBox(Feature f) {
    double[] bx = { 1e9, 1e9, 1e9, -1e9, -1e9, -1e9 };
    object[] ff = (object[])f.GetFaces(); if (ff == null) return null;
    foreach (object o in ff) { double[] b = (double[])((Face2)o).GetBox();
      for (int k = 0; k < 3; k++) { bx[k] = Math.Min(bx[k], Math.Min(b[k], b[k + 3])); bx[k + 3] = Math.Max(bx[k + 3], Math.Max(b[k], b[k + 3])); } }
    return bx;
  }
  static double Vol(ModelDoc2 doc) { doc.ForceRebuild3(false); MassProperty mp = (MassProperty)doc.Extension.CreateMassProperty(); return mp == null ? 0 : mp.Volume * 1e9; }
  // round hole along part Y at model (x, z), through all both ways from the Top Plane; the sketch's vertical sign is
  // checked from the cut faces. Reports the volume removed (mm3).
  public static string HoleY(ModelDoc2 doc, double x, double z, double dia, string name) {
    double v0 = Vol(doc); string tried = "";
    foreach (int s in new int[] { -1, 1 }) {
      if (!Sketch(doc, "Top Plane")) return "no Top Plane";
      doc.SketchManager.CreateCircleByRadius(x, s * z, 0, dia / 2); doc.SketchManager.AddToDB = false;
      Feature f = (Feature)doc.FeatureManager.FeatureCut4(false, false, false, (int)swEndConditions_e.swEndCondThroughAll, (int)swEndConditions_e.swEndCondThroughAll, 0, 0,
        false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false, (int)swStartConditions_e.swStartSketchPlane, 0, false, false);
      if (f == null) { Drop(doc); tried += " s" + s + ":null"; continue; }
      double[] b = FBox(f);
      if (b != null && Math.Abs((b[2] + b[5]) / 2 - z) < 5e-5 && Math.Abs((b[0] + b[3]) / 2 - x) < 5e-5) {
        f.Name = name; return string.Format("{0}: ok, removed {1:F2} mm3 (faces Y {2:F2}..{3:F2})", name, v0 - Vol(doc), b[1] * 1000, b[4] * 1000); }
      tried += string.Format(" s{0}:z {1:F2}", s, b == null ? 0 : (b[2] + b[5]) / 2 * 1000);
      f.Select2(false, 0); doc.Extension.DeleteSelection2((int)swDeleteSelectionOptions_e.swDelete_Absorbed);
    }
    return name + ": FAILED" + tried;
  }
  // round hole along part X at model (y, z), cut blind 'depth' from the Right Plane (X 0) toward side (-1 / +1);
  // tries both sketch-axis signs and both directions, keeps the one with faces on that side centred on (y, z).
  public static string HoleX(ModelDoc2 doc, double y, double z, double dia, double depth, int side, string name) {
    double v0 = Vol(doc); string tried = "";
    foreach (int s in new int[] { 1, -1 }) foreach (bool dir in new bool[] { false, true }) {
      if (!Sketch(doc, "Right Plane")) return "no Right Plane";
      doc.SketchManager.CreateCircleByRadius(s * z, y, 0, dia / 2); doc.SketchManager.AddToDB = false;
      Feature f = (Feature)doc.FeatureManager.FeatureCut4(true, false, dir, (int)swEndConditions_e.swEndCondBlind, 0, depth, 0,
        false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false, (int)swStartConditions_e.swStartSketchPlane, 0, false, false);
      if (f == null) { Drop(doc); tried += " null"; continue; }
      double[] b = FBox(f);
      bool ok = b != null && (side < 0 ? b[3] < 0 : b[0] > 0) && Math.Abs((b[2] + b[5]) / 2 - z) < 5e-5 && Math.Abs((b[1] + b[4]) / 2 - y) < 5e-5;
      if (ok) { f.Name = name; return string.Format("{0}: ok, removed {1:F2} mm3 (faces X {2:F2}..{3:F2})", name, v0 - Vol(doc), b[0] * 1000, b[3] * 1000); }
      tried += string.Format(" s{0}d{1}:X {2:F1}..{3:F1} z {4:F2}", s, dir ? 1 : 0, b == null ? 0 : b[0] * 1000, b == null ? 0 : b[3] * 1000, b == null ? 0 : (b[2] + b[5]) / 2 * 1000);
      f.Select2(false, 0); doc.Extension.DeleteSelection2((int)swDeleteSelectionOptions_e.swDelete_Absorbed);
    }
    return name + ": FAILED" + tried;
  }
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
  public static string Box(ModelDoc2 doc, string name) {
    Component2 c = Find(doc, name); if (c == null) return name + ": not found";
    double[] b = (double[])c.GetBox(false, false);
    return String.Format("{0}: X {1:F2}..{2:F2}  Y {3:F2}..{4:F2}  Z {5:F2}..{6:F2}", name, b[0]*1000, b[3]*1000, b[1]*1000, b[4]*1000, b[2]*1000, b[5]*1000);
  }
  // replace every instance of the component's part
  public static string ReplaceAll(ModelDoc2 asmDoc, string compName, string newPath) {
    Component2 c = Find(asmDoc, compName); if (c == null) return "replace: " + compName + " not found";
    asmDoc.ClearSelection2(true); c.Select4(false, null, false);
    bool ok = ((AssemblyDoc)asmDoc).ReplaceComponents2(newPath, "", true, 0, true);
    return "replace all " + compName + " -> " + System.IO.Path.GetFileName(newPath) + ": " + ok;
  }
  // deletes solid bodies smaller than maxMm3 (the team thigh carries a loose 6 x 5 mm peg body in the knee window)
  public static string DeleteSmallBodies(ModelDoc2 doc, double maxMm3, string name) {
    string r = name + ":"; int n = 0;
    foreach (object o in (object[])((PartDoc)doc).GetBodies2((int)swBodyType_e.swSolidBody, true)) {
      Body2 b = (Body2)o; double[] mp = (double[])b.GetMassProperties(1000); double v = mp[3] * 1e9;
      if (v >= maxMm3) continue;
      double[] x = (double[])b.GetBodyBox();
      doc.ClearSelection2(true); b.Select2(false, null);
      Feature f = (Feature)doc.FeatureManager.InsertDeleteBody2(false);
      if (f == null) { r += " delete FAILED"; continue; }
      if (n == 0) f.Name = name; n++;
      r += string.Format(" deleted body {0:F1} mm3 box ({1:F1},{2:F1},{3:F1})-({4:F1},{5:F1},{6:F1})", v, x[0]*1000, x[1]*1000, x[2]*1000, x[3]*1000, x[4]*1000, x[5]*1000);
    }
    int left = ((object[])((PartDoc)doc).GetBodies2((int)swBodyType_e.swSolidBody, true)).Length;
    return r + " | bodies left " + left;
  }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" +(Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '') + "`n" + $hw) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$stlDir = Join-Path $root "STL for printing"
function mm([double[]]$v) { ,[double[]]($v | ForEach-Object { $_ / 1000.0 }) }
function vol([string]$rep) { [double]([regex]::Match($rep, 'volume ([\d.]+)').Groups[1].Value) }
$log = @("build_revJ_hardware $(Get-Date -Format s)")

# ---------------- hardware definitions
$hwParts = [ordered]@{
  "204" = @{ file = "204-A M2 hex nut";              kind = "nut";   s = 4.0; m = 1.6; d = 2.0 }
  "205" = @{ file = "205-A M2x8 pan head screw";     kind = "screw"; dk = 4.0; k = 1.6; d = 2.0; L = 8 }
  "206" = @{ file = "206-A M2x10 pan head screw";    kind = "screw"; dk = 4.0; k = 1.6; d = 2.0; L = 10 }
  "207" = @{ file = "207-A M2.5x16 pan head screw";  kind = "screw"; dk = 5.0; k = 2.0; d = 2.5; L = 16 }
  "208" = @{ file = "208-A M2.5 hex nut";            kind = "nut";   s = 5.0; m = 2.0; d = 2.5 }
  "209" = @{ file = "209-A M2x4 servo horn screw";   kind = "screw"; dk = 4.0; k = 1.3; d = 2.0; L = 4 }
  "210" = @{ file = "210-A servo horn double arm drilled"; kind = "horn" }
}
foreach ($k in $hwParts.Keys) { $hwParts[$k].path = Join-Path $np "$($hwParts[$k].file).SLDPRT" }
# the existing battery-mount hardware, renamed to the numbering rule
$renamed = @(
  @{ old = "M3 hex nut";              new = "201-A M3 hex nut";              comp = "M3 hex nut-11" },
  @{ old = "M3x8 socket head screw";  new = "202-A M3x8 socket head screw";  comp = "M3x8 socket head screw-5" },
  @{ old = "M3x10 flat head screw";   new = "203-A M3x10 flat head screw";   comp = "M3x10 flat head screw-6" })

# horn outline (horn x, z; z along the arms, hub at 0): the link's horn pocket (tips r2 at z -16.97 / +16.2, hub r3.6)
function arcpts([double]$cx, [double]$cz, [double]$r, [double]$a0, [double]$a1, [int]$n) {
  $p = @(); for ($i = 0; $i -le $n; $i++) { $a = ($a0 + ($a1 - $a0) * $i / $n) * [Math]::PI / 180; $p += @(($cx + $r * [Math]::Cos($a)), ($cz + $r * [Math]::Sin($a))) }; ,$p
}
$hornXZ = @()
# 0.05 mm smaller than the pocket all round (r 1.95 tips, r 3.55 hub) so the faceted arcs don't graze the pocket
$hornXZ += arcpts 0 -16.97 1.95 0 -180 12           # bottom tip, round to the other side
$hornXZ += arcpts 0 0 3.55 (180 + 10.6) (180 - 11.0) 4  # hub, left side
$hornXZ += arcpts 0 16.2 1.95 180 0 12              # top tip
$hornXZ += arcpts 0 0 3.55 11.0 -10.6 4             # hub, right side back to the start
$hornSk = @(); for ($i = 0; $i -lt $hornXZ.Count; $i += 2) { $hornSk += $hornXZ[$i]; $hornSk += -$hornXZ[$i + 1] }   # Top Plane sketch (x, -z)

[SwTools]::Connect($false) | Out-Null
try {
  # ---------------- 1. hardware parts
  foreach ($k in $hwParts.Keys) {
    $h = $hwParts[$k]
    $log += [SwBuild]::NewPartFile($h.path); $d = [SwTools]::OpenEditable($h.path)
    switch ($h.kind) {
      "screw" {
        $log += [SwBuild]::CirclesTop($d, (mm @(0, 0, ($h.dk / 2))), $h.k / 1000, $false, "Head")
        $log += [SwBuild]::CirclesTop($d, (mm @(0, 0, ($h.d / 2))), $h.L / 1000, $true, "Shank")
      }
      "nut" {
        $r = $h.s / [Math]::Sqrt(3)
        $hex = mm (0..5 | ForEach-Object { $a = $_ * [Math]::PI / 3; $r * [Math]::Cos($a); $r * [Math]::Sin($a) })
        $log += [SwBuild]::PolyExtrudeM($d, $hex, 0.0, $h.m / 1000, "Hex", $false)
        $log += [SwBuild]::HolesThrough($d, (mm @(0, 0, $h.d)), "Bore")
      }
      "horn" {
        $log += [SwBuild]::PolyExtrudeM($d, (mm $hornSk), 0.0, 0.002, "Arms", $false)
        $log += [SwBuild]::CirclesTop($d, (mm @(0, 0, 3.6)), 0.003, $false, "Hub")
        $log += [SwBuild]::HolesThrough($d, (mm @(0, 0, 5.0)), "Spline bore")
        $log += [HW]::HoleY($d, 0, -0.0135, 0.0022, "Drilled hole -13.5")
        $log += [HW]::HoleY($d, 0, 0.0135, 0.0022, "Drilled hole +13.5")
      }
    }
    $log += [SwBuild]::SetAbs($d)
    $log += "$($h.file): " + [SwBuild]::Report($d)
    $log += [SwBuild]::Save($d); [SwTools]::CloseAll()
  }
  foreach ($r in $renamed) { Copy-Item (Join-Path $np "$($r.old).SLDPRT") (Join-Path $np "$($r.new).SLDPRT") -Force; $log += "copied $($r.old) -> $($r.new)" }

  # ---------------- 2. new part revs
  $revs = @(
    @{ src = "101-H arduino chassis revH usb"; dst = "101-J arduino chassis revJ hardware"; oldLabel = "Part number 101-H"; text = "101 J"; num = "101-J"
       face = @(0, -5, 31); dir = @(1, 0, 0); h = 6.0; dep = 0.6; stl = "print 1"; comp = "101-H arduino chassis revH usb-1" },
    @{ src = "104-B thigh linkage opt"; dst = "104-C thigh linkage M2 horn"; oldLabel = "Part number 104-B"; text = "104 C"; num = "104-C"
       face = @(0, 5, 25.5); dir = @(1, 0, 0); h = 4.5; dep = 0.6; stl = "print 2"; comp = "104-B thigh linkage opt-1" },
    @{ src = "105-B shin and foot ch5 opt fillets"; dst = "105-C shin and foot M2 horn"; oldLabel = "Part number 105-B"; text = "105 C"; num = "105-C"
       face = @(0, 15, 7.5); dir = @(1, 0, 0); h = 5.0; dep = 0.6; stl = "print 2"; comp = "105-B shin and foot ch5 opt fillets-1" })
  foreach ($p in $revs) {
    $dst = Join-Path $np "$($p.dst).SLDPRT"; $p.path = $dst
    Copy-Item (Join-Path $np "$($p.src).SLDPRT") $dst -Force
    $d = [SwTools]::OpenEditable($dst)
    $v0 = vol ([SwBuild]::Report($d)); $log += "$($p.num) from $($p.src): " + [SwBuild]::Report($d)
    $log += [SwBuild]::DeleteFeature($d, $p.oldLabel)
    $v1 = vol ([SwBuild]::Report($d))
    switch ($p.num) {
      "101-J" {
        foreach ($z in 9.0, -20.0) {
          $log += [HW]::HoleX($d, 0.0281, $z / 1000, 0.0024, 0.050, -1, "Hip tab hole M2 -X z$z")
          $log += [HW]::HoleX($d, 0.0281, $z / 1000, 0.0024, 0.050, 1, "Hip tab hole M2 +X z$z")
        }
        foreach ($sx in 1, -1) { foreach ($sz in 1, -1) { $log += [HW]::HoleY($d, $sx * 0.0373, $sz * 0.0223, 0.0029, "Carrier hole M2.5 $sx $sz") } }
      }
      "104-C" {
        foreach ($z in 86.5, 113.5) { $log += [HW]::HoleY($d, 0, $z / 1000, 0.0022, "Horn hole M2 z$z") }
        foreach ($z in -9.1, 19.9) { $log += [HW]::HoleY($d, 0, $z / 1000, 0.0024, "Knee servo tab hole M2 z$z") }
        $log += [HW]::DeleteSmallBodies($d, 500, "Loose peg removed")
      }
      "105-C" { foreach ($z in 86.5, 113.5) { $log += [HW]::HoleY($d, 0, $z / 1000, 0.0022, "Horn hole M2 z$z") } }
    }
    if ($log[-1] -match 'FAILED' -or ($log | Select-Object -Last 8 | Where-Object { $_ -match 'FAILED' })) { throw "hole cut failed on $($p.num)" }
    $v2 = vol ([SwBuild]::Report($d))
    $fp = [double[]]($p.face | ForEach-Object { $_ / 1000.0 })
    $r = [SwBuild]::EngraveText($d, $fp, [double[]]$p.dir, $p.text, $p.h / 1000.0, $p.dep / 1000.0, "Part number $($p.num)")
    $m = [regex]::Match($r, 'sketch x axis = model \(([-\d.]+), ([-\d.]+), ([-\d.]+)\)')
    if ($m.Success) { $log += $r; $ax = [double[]]@([double]$m.Groups[1].Value, [double]$m.Groups[2].Value, [double]$m.Groups[3].Value)
      $r = [SwBuild]::EngraveText($d, $fp, $ax, $p.text, $p.h / 1000.0, $p.dep / 1000.0, "Part number $($p.num)") }
    $log += $r
    if ($r -notmatch ': ok') { throw "label failed on $($p.num): $r" }
    $log += "$($p.num): old label +$('{0:F3}' -f ($v1 - $v0)) cm3, holes $('{0:F3}' -f ($v2 - $v1)) cm3 | " + [SwBuild]::Report($d)
    $log += [SwBuild]::Save($d)
    $log += [SwTools]::ExportViews($d, $np, "label_$($p.num)")
    [SwTools]::CloseAll()
  }

  # ---------------- 3. assembly rev J
  $asmG = Join-Path $np "walker assy revG.SLDASM"; $asmJ = Join-Path $np "walker assy revJ.SLDASM"
  Copy-Item $asmG $asmJ -Force
  $a = [SwTools]::OpenEditable($asmJ)
  foreach ($p in $revs) { $log += [HW]::ReplaceAll($a, $p.comp, $p.path) }
  foreach ($r in $renamed) { $log += [HW]::ReplaceAll($a, $r.comp, (Join-Path $np "$($r.new).SLDPRT")) }
  $names = [HW]::Names($a); $log += "components after replace: " + ($names -join ', ')
  $th = @($names | Where-Object { $_ -like "104-C*" }); $sh = @($names | Where-Object { $_ -like "105-C*" })
  $chN = @($names | Where-Object { $_ -like "101-J*" })[0]; $caN = @($names | Where-Object { $_ -like "Arduino Nano Motor Carrier*" })[0]
  if ($th.Count -ne 2 -or $sh.Count -ne 2 -or -not $chN -or -not $caN) { throw "links/chassis/carrier not found after replace" }
  # local point (mm) of a component -> assembly (mm), and the assembly direction of its local +Y
  function L2A($tf, [double[]]$l) { ,[double[]]@(0..2 | ForEach-Object { $l[0] * $tf[$_] + $l[1] * $tf[3 + $_] + $l[2] * $tf[6 + $_] + $tf[9 + $_] }) }
  $RX = @{ "+X" = @{ screw = [double[]]@(0, 1, 0, -1, 0, 0, 0, 0, 1); nut = [double[]]@(0, -1, 0, 1, 0, 0, 0, 0, 1) }
           "-X" = @{ screw = [double[]]@(0, -1, 0, 1, 0, 0, 0, 0, 1); nut = [double[]]@(0, 1, 0, -1, 0, 0, 0, 0, 1) }
           "-Y" = @{ screw = [double[]]@(1, 0, 0, 0, 1, 0, 0, 0, 1);  nut = [double[]]@(1, 0, 0, 0, -1, 0, 0, 0, -1) } }
  $placed = @{}
  function Put([string]$num, [double[]]$rot, [double[]]$p, [string]$what) {
    $path = $hwParts[$num].path
    $r = [SwBuild]::Add($a, $path, ($p[0] + 50) / 1000, $p[1] / 1000, $p[2] / 1000)
    if ($r -notmatch '^added (.*)$') { return "ADD FAILED $num ($what): $r" }
    $n = $Matches[1]; $null = [SwBuild]::Place($a, $n, $rot, $p[0] / 1000, $p[1] / 1000, $p[2] / 1000)
    $placed[$num] = 1 + [int]$placed[$num]
    "{0,-40} {1,-34} at ({2:F2}, {3:F2}, {4:F2})" -f $n, $what, $p[0], $p[1], $p[2]
  }
  function Get-AxisDir($tf) { if ($tf[3] -gt 0.9) { "+X" } elseif ($tf[3] -lt -0.9) { "-X" } else { throw "link thickness axis is not along X" } }
  # servo horns, horn screws + nuts on every link (thighs: hip; shins: knee). Link local: Y 0 outer face, Y 5 servo side, hub z 100.
  foreach ($ln in ($th + $sh)) {
    $tf = [HW]::Tf($a, $ln); $dd = Get-AxisDir $tf
    $hr = [double[]]@((-$tf[0]), (-$tf[1]), (-$tf[2]), (-$tf[3]), (-$tf[4]), (-$tf[5]), $tf[6], $tf[7], $tf[8])
    $log += Put "210" $hr (L2A $tf @(0, 5, 100)) "horn on $ln"
    $log += Put "209" $RX[$dd].screw (L2A $tf @(0, 2, 100)) "horn screw into the spline, $ln"
    foreach ($z in 86.5, 113.5) {
      $log += Put "205" $RX[$dd].screw (L2A $tf @(0, 0, $z)) "horn M2x8, $ln z$z"
      $log += Put "204" $RX[$dd].nut (L2A $tf @(0, 5, $z)) "horn nut, $ln z$z"
    }
  }
  # knee servo tabs on the thighs (tab 2 mm thick on the thigh's servo-side face, Y 5..7)
  foreach ($ln in $th) {
    $tf = [HW]::Tf($a, $ln); $dd = Get-AxisDir $tf
    foreach ($z in -9.1, 19.9) {
      $log += Put "206" $RX[$dd].screw (L2A $tf @(0, 0, $z)) "knee tab M2x10, $ln z$z"
      $log += Put "204" $RX[$dd].nut (L2A $tf @(0, 7, $z)) "knee tab nut, $ln z$z"
    }
  }
  # hip servo tabs on the chassis side walls (tab outer face 2 mm outside the wall, nut on the wall's inner face)
  $tc = [HW]::Tf($a, $chN)
  foreach ($z in 9.0, -20.0) {
    $log += Put "206" $RX["+X"].screw (L2A $tc @(-48, 28.1, $z)) "hip tab M2x10, -X wall z$z"
    $log += Put "204" $RX["+X"].nut (L2A $tc @(-41, 28.1, $z)) "hip tab nut, -X wall z$z"
    $log += Put "206" $RX["-X"].screw (L2A $tc @(48, 28.1, $z)) "hip tab M2x10, +X wall z$z"
    $log += Put "204" $RX["-X"].nut (L2A $tc @(41, 28.1, $z)) "hip tab nut, +X wall z$z"
  }
  # Motor Carrier: M2.5x16 from the top through the board and the standoff, nut under the floor (chassis Y -12)
  $tcar = [HW]::Tf($a, $caN)
  foreach ($sx in 1, -1) { foreach ($sz in 1, -1) {
    $ph = L2A $tcar @(($sx * 37.3), -0.07, ($sz * 22.3))
    $log += Put "207" $RX["-Y"].screw $ph "carrier M2.5x16 $sx $sz"
    $pc = L2A $tc @(0, -12, 0)
    $log += Put "208" $RX["-Y"].nut ([double[]]@($ph[0], $pc[1], $ph[2])) "carrier nut $sx $sz"
  } }
  $log += "placed: " + (($placed.Keys | Sort-Object | ForEach-Object { "$_ x$($placed[$_])" }) -join ', ')
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwTools]::ExportViews($a, $np, "assembly_revJ")
  $log += [SwBuild]::Save($a)
  [SwTools]::CloseAll()
  foreach ($p in $revs) { $log += [SwTools]::ExportStlFine($p.path, (Join-Path $stlDir "$($p.dst) ($($p.stl)).stl")) }
} catch { $log += "ERROR: $_ $($_.ScriptStackTrace)" }
finally { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() }
$log | Out-File (Join-Path $PSScriptRoot "build_revJ_hardware_log.txt") -Encoding utf8
$log
