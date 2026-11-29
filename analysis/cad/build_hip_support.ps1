# build_hip_support.ps1 - outer hip support (2026-11-27): holds each thigh on BOTH sides of the hip, so the hip servo's
# shaft no longer carries the sideways bending alone. Standing on one foot the robot leans 7.5 deg toward the lifted leg
# (asbuilt_100mm_legs.md section 9); this is the first hardware fix tried for that. TRIAL PARTS: in "walker assy revJ hip support.SLDASM" (build_revJ_hip_support.ps1), not in rev J.
#
# Hip coordinates used below (mm): x out from the robot's midline, y up from the hip axis, z forward.
#   chassis wall outer face x 46 (wall 41..46, top y 13.9) | hip servo tabs x 46..48, tab screws at y 0, z +9.07 / -19.93
#   servo case to x 50, gear housing to x 55, spline to x 58 | thigh plate x 55..60, round top r 20 about the hip axis
#   horn screws: heads on the thigh's outer face (to x 61.6), tips to x 52, 13.5 mm from the axis
#
# New and changed parts:
#   106-A hip support body LEFT, 107-A hip support body RIGHT (mirror images). A 5 mm foot plate against the wall, held by
#         the two hip-servo tab screws (now M2 x 12): window for the servo case, 2.1 mm pockets for the servo tabs. An
#         upright against the wall above the servo, and an arch that passes 2.5 mm over the thigh's round top.
#   108-A hip support outer leg (one part, used on both sides). A tongue that lies on the arch (2 x M2 x 8 from the top
#         into 1.8 mm pilot holes in the arch), a 5 mm plate down the outside, and a journal ring 11.7 mm long on the hip
#         axis (bore 12.3). It goes on from outside AFTER the thigh, which is why the bracket is two pieces: with the
#         thigh on, the servo tab screws cannot be reached, and with a one-piece bracket on first the thigh cannot go on.
#   104-D thigh = 104-C plus a pivot boss on the outer face at the hip axis (flange 18 x 2, journal 12 x 14 long, the
#         existing 6 mm hole carried through so the horn's centre screw can still be reached), and the top 11 mm of the
#         two outer ribs cut away (they would sweep through the journal ring).
# Print 106 / 107 / 108 standing on their FRONT face (z +): every shape is a straight extrusion from that face, and the
# journal ring has a 45 deg point on that side so it needs no support.
# Frames: bodies: X = y (up), Y = 46 - x (0 = the wall, the part is on -Y), left Z = z, right Z = -z.
#         outer leg: X = y (up), Y = x - 74 (0 = its outside face), Z = -z.   thigh: as 104-C (Y 0 outer face, hub x 0, z 100).
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$hs = @"
public static class HS {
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
  public static double Vol(ModelDoc2 doc) { doc.ForceRebuild3(false); MassProperty mp = (MassProperty)doc.Extension.CreateMassProperty(); return mp == null ? 0 : mp.Volume * 1e9; }
  static void Kill(ModelDoc2 doc, Feature f) { f.Select2(false, 0); doc.Extension.DeleteSelection2((int)swDeleteSelectionOptions_e.swDelete_Absorbed); }
  // round hole along part Y at model (x, z), through all both ways from the Top Plane (as build_revJ_hardware.ps1)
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
      Kill(doc, f);
    }
    return name + ": FAILED" + tried;
  }
  // round hole along part X at model (y, z), cut blind 'depth' from the Right Plane (X 0) toward side (-1 / +1)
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
      tried += string.Format(" s{0}d{1}:X {2:F1}..{3:F1} y {4:F2} z {5:F2}", s, dir ? 1 : 0, b == null ? 0 : b[0] * 1000, b == null ? 0 : b[3] * 1000, b == null ? 0 : (b[1] + b[4]) / 2 * 1000, b == null ? 0 : (b[2] + b[5]) / 2 * 1000);
      Kill(doc, f);
    }
    return name + ": FAILED" + tried;
  }
  // round boss along part Y from the Top Plane at model (x, z), 'depth' long toward -Y (side < 0) or +Y, merged.
  // Checked from the boss faces: centred on (x, z) and lying on the asked side.
  public static string BossY(ModelDoc2 doc, double x, double z, double r, double depth, int side, string name) {
    double v0 = Vol(doc); string tried = "";
    foreach (int s in new int[] { -1, 1 }) foreach (bool dir in new bool[] { false, true }) {
      if (!Sketch(doc, "Top Plane")) return "no Top Plane";
      doc.SketchManager.CreateCircleByRadius(x, s * z, 0, r); doc.SketchManager.AddToDB = false;
      Feature f = (Feature)doc.FeatureManager.FeatureExtrusion3(true, false, dir, (int)swEndConditions_e.swEndCondBlind, 0, depth, 0, false, false, false, false, 0, 0,
        false, false, false, false, true, true, true, (int)swStartConditions_e.swStartSketchPlane, 0, false);
      if (f == null) { Drop(doc); tried += " null"; continue; }
      double[] b = FBox(f);
      bool ok = b != null && Math.Abs((b[2] + b[5]) / 2 - z) < 5e-5 && Math.Abs((b[0] + b[3]) / 2 - x) < 5e-5
                && (side < 0 ? (Math.Abs(b[1] + depth) < 5e-5 && b[4] < 5e-5) : (Math.Abs(b[4] - depth) < 5e-5 && b[1] > -5e-5));
      if (ok) { f.Name = name; return string.Format("{0}: ok, added {1:F2} mm3 (faces Y {2:F2}..{3:F2})", name, Vol(doc) - v0, b[1] * 1000, b[4] * 1000); }
      tried += string.Format(" s{0}d{1}:Y {2:F1}..{3:F1} z {4:F2}", s, dir ? 1 : 0, b == null ? 0 : b[1] * 1000, b == null ? 0 : b[4] * 1000, b == null ? 0 : (b[2] + b[5]) / 2 * 1000);
      Kill(doc, f);
    }
    return name + ": FAILED" + tried;
  }
  // closed polygon (Top Plane sketch coordinates) cut blind 'depth' from the Top Plane toward -Y (side < 0) or +Y only.
  // Checked from the cut faces: all on the asked side. Reports the volume removed and the faces' box.
  public static string CutYSide(ModelDoc2 doc, double[] xy, double depth, int side, string name) {
    double v0 = Vol(doc); string tried = "";
    foreach (bool dir in new bool[] { false, true }) {
      if (!Sketch(doc, "Top Plane")) return "no Top Plane";
      int n = xy.Length / 2;
      for (int i = 0; i < n; i++) { int j = (i + 1) % n; doc.SketchManager.CreateLine(xy[2 * i], xy[2 * i + 1], 0, xy[2 * j], xy[2 * j + 1], 0); }
      doc.SketchManager.AddToDB = false;
      Feature f = (Feature)doc.FeatureManager.FeatureCut4(true, false, dir, (int)swEndConditions_e.swEndCondBlind, 0, depth, 0,
        false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false, (int)swStartConditions_e.swStartSketchPlane, 0, false, false);
      if (f == null) { Drop(doc); tried += " null"; continue; }
      double[] b = FBox(f);
      // GetBox is loose by up to about 0.2 mm (the exported STL is exact), so the side test allows 0.5 mm
      bool ok = b != null && (side < 0 ? b[4] < 5e-4 : b[1] > -5e-4);
      if (ok) { f.Name = name; return string.Format("{0}: ok, removed {1:F2} mm3 (faces X {2:F2}..{3:F2} Y {4:F2}..{5:F2} Z {6:F2}..{7:F2})", name, v0 - Vol(doc),
        b[0] * 1000, b[3] * 1000, b[1] * 1000, b[4] * 1000, b[2] * 1000, b[5] * 1000); }
      tried += string.Format(" d{0}:Y {1:F1}..{2:F1}", dir ? 1 : 0, b == null ? 0 : b[1] * 1000, b == null ? 0 : b[4] * 1000);
      Kill(doc, f);
    }
    return name + ": FAILED" + tried;
  }
  // closed polygon (Top Plane sketch coordinates) cut through all along part Y, both ways. Reports the volume removed.
  public static string PolyCutThroughY(ModelDoc2 doc, double[] xy, string name) {
    double v0 = Vol(doc);
    if (!Sketch(doc, "Top Plane")) return "no Top Plane";
    int n = xy.Length / 2;
    for (int i = 0; i < n; i++) { int j = (i + 1) % n; doc.SketchManager.CreateLine(xy[2 * i], xy[2 * i + 1], 0, xy[2 * j], xy[2 * j + 1], 0); }
    doc.SketchManager.AddToDB = false;
    Feature f = (Feature)doc.FeatureManager.FeatureCut4(false, false, false, (int)swEndConditions_e.swEndCondThroughAll, (int)swEndConditions_e.swEndCondThroughAll, 0, 0,
      false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false, (int)swStartConditions_e.swStartSketchPlane, 0, false, false);
    if (f == null) { Drop(doc); return name + ": FAILED"; }
    f.Name = name; return string.Format("{0}: ok, removed {1:F2} mm3", name, v0 - Vol(doc));
  }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '') + "`n" + $hs) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$stlDir = Join-Path $root "STL for printing"
function mm([double[]]$v) { ,[double[]]($v | ForEach-Object { $_ / 1000.0 }) }
# rectangle y0..y1 (up) by z0..z1 (forward) as a Top Plane sketch polygon; zs = sign of the sketch's vertical axis for z
function rect([double]$y0, [double]$y1, [double]$z0, [double]$z1, [int]$zs) { mm @($y0, ($zs * $z0), $y1, ($zs * $z0), $y1, ($zs * $z1), $y0, ($zs * $z1)) }
function engrave($d, [double[]]$face, [double[]]$dir, [string]$text, [double]$h, [string]$name) {
  $r = [SwBuild]::EngraveText($d, $face, $dir, $text, $h / 1000.0, 0.0006, $name)
  $m = [regex]::Match($r, 'sketch x axis = model \(([-\d.]+), ([-\d.]+), ([-\d.]+)\)')
  if ($m.Success) { $ax = [double[]]@([double]$m.Groups[1].Value, [double]$m.Groups[2].Value, [double]$m.Groups[3].Value)
    $r = $r + " | retry: " + [SwBuild]::EngraveText($d, $face, $ax, $text, $h / 1000.0, 0.0006, $name) }
  $r
}
$log = @("build_hip_support $(Get-Date -Format s)")

# ---------------- dimensions (hip coordinates, mm)
$xWall = 46.0; $footT = 5.0; $tabPocket = 2.1; $upT = 5.5; $archEnd = 62.0
$footY = @(-8.0, 13.9); $footZ = @(-24.5, 14.0)                      # bottom at -8: the USB hole in the +X wall is y -17.5..-8.0, z +-6.25
$winY = 6.6; $winZ = @(-17.3, 6.5); $tabZ = @(-22.4, 11.6)          # servo case window; outer ends of the tab pockets
$tabHoleZ = @(9.07, -19.93); $tabHoleD = 2.4
$upY = @(6.6, 27.5); $archY = @(22.5, 27.5); $colZ = @(-9.5, 14.0)   # upright and arch
$jointX = @(53.5, 59.0); $pilotD = 1.8; $clearD = 2.4                # M2 x 8 from the top: tongue 3 + arch 5
$xOut = 74.0; $tongT = 3.0; $legT = 5.0; $legY0 = 8.0
$ringR = 9.5; $ringX0 = 62.3; $boreD = 12.3                          # journal ring x 62.3..74
$halfW = [Math]::Round($ringR * [Math]::Sqrt(2), 2)                  # 13.44: the ring's 45 deg point ends on the print face
$bossD = 12.0; $bossLen = 14.0; $flangeD = 18.0; $flangeT = 2.0; $ribCutZ = @(84.0, 95.5)   # thigh (its own frame, z 100 = hip)

foreach ($f in "106-A hip support body left", "107-A hip support body right", "108-A hip support outer leg", "104-D thigh linkage hip boss") {
  $p = Join-Path $np "$f.SLDPRT"; if (Test-Path $p) { Remove-Item $p -Force }     # this script's own outputs: rebuilt from scratch
}
[SwTools]::Connect($false) | Out-Null
try {
  # ---------------- 106-A / 107-A: support bodies (mirror images)
  foreach ($b in @(@{ num = "106-A"; file = "106-A hip support body left"; text = "106 A"; zs = -1 }, @{ num = "107-A"; file = "107-A hip support body right"; text = "107 A"; zs = 1 })) {
    $path = Join-Path $np "$($b.file).SLDPRT"; $zs = $b.zs; $zm = -$zs      # model Z = zm * z
    $log += [SwBuild]::NewPartFile($path); $d = [SwTools]::OpenEditable($path)
    $log += [SwBuild]::PolyExtrudeM($d, (rect $footY[0] $footY[1] $footZ[0] $footZ[1] $zs), 0.0, -$footT / 1000, "Foot plate", $true)
    $log += [SwBuild]::PolyExtrudeM($d, (rect $upY[0] $upY[1] $colZ[0] $colZ[1] $zs), 0.0, -$upT / 1000, "Upright", $true)
    $log += [SwBuild]::PolyExtrudeM($d, (rect $archY[0] $archY[1] $colZ[0] $colZ[1] $zs), 0.0, -($archEnd - $xWall) / 1000, "Arch", $true)
    $v0 = [HS]::Vol($d)
    # pockets before the window: PolyCutY checks its own cut faces, and a cut made next to the window shares the window's
    $log += [SwBuild]::PolyCutY($d, (rect (-$winY) $winY $tabZ[0] $winZ[0] $zs), -$tabPocket / 1000, 0.001, "Tab pocket rear")
    $log += [SwBuild]::PolyCutY($d, (rect (-$winY) $winY $winZ[1] $tabZ[1] $zs), -$tabPocket / 1000, 0.001, "Tab pocket front")
    $log += [HS]::PolyCutThroughY($d, (rect (-$winY) $winY $winZ[0] $winZ[1] $zs), "Servo case window")
    $v1 = [HS]::Vol($d)
    $expCut = 2 * $winY * (($winZ[1] - $winZ[0]) * $footT + (($winZ[0] - $tabZ[0]) + ($tabZ[1] - $winZ[1])) * $tabPocket)
    $log += "$($b.num): window + tab pockets removed $('{0:F1}' -f ($v0 - $v1)) mm3 (expected $('{0:F1}' -f $expCut))"
    foreach ($z in $tabHoleZ) { $log += [HS]::HoleY($d, 0.0, $zm * $z / 1000, $tabHoleD / 1000, "Tab screw hole M2 z$z") }
    foreach ($x in $jointX) { $log += [HS]::HoleX($d, ($xWall - $x) / 1000, 0.0, $pilotD / 1000, 0.035, 1, "Pilot hole M2 x$x") }
    $log += engrave $d ([double[]]@(0.0145, (-$upT / 1000), ($zm * 0.00225))) ([double[]]@(0, 0, 1)) $b.text 4.0 "Part number $($b.num)"
    $log += [SwBuild]::SetAbs($d)
    $log += "$($b.num): " + [SwBuild]::Report($d)
    $log += [SwBuild]::Save($d)
    $log += [SwTools]::ExportViews($d, $np, "hip_support_$($b.num)")
    [SwTools]::CloseAll()
    $b.path = $path
    $log += [SwTools]::ExportStlFine($path, (Join-Path $stlDir "$($b.file) (print 1).STL"))
  }

  # ---------------- 108-A: outer leg (same part on both sides)
  $path8 = Join-Path $np "108-A hip support outer leg.SLDPRT"
  $log += [SwBuild]::NewPartFile($path8); $d = [SwTools]::OpenEditable($path8)
  $log += [SwBuild]::PolyExtrudeM($d, (rect $archY[1] ($archY[1] + $tongT) (-$halfW) $halfW 1), 0.0, -($xOut - $xWall) / 1000, "Tongue", $true)
  $log += [SwBuild]::PolyExtrudeM($d, (rect $legY0 ($archY[1] + $tongT) (-$halfW) $halfW 1), 0.0, -$legT / 1000, "Leg plate", $true)
  $tear = New-Object System.Collections.Generic.List[double]
  $tear.Add(0.0); $tear.Add($ringR * [Math]::Sqrt(2) / 1000)             # the point, toward z + (the print face)
  for ($a = 45; $a -le 315; $a += 5) { $t = $a * [Math]::PI / 180; $tear.Add($ringR * [Math]::Sin($t) / 1000); $tear.Add($ringR * [Math]::Cos($t) / 1000) }
  $log += [SwBuild]::PolyExtrudeM($d, $tear.ToArray(), 0.0, -($xOut - $ringX0) / 1000, "Journal ring", $true)
  $log += [HS]::HoleY($d, 0.0, 0.0, $boreD / 1000, "Journal bore")
  foreach ($x in $jointX) { $log += [HS]::HoleX($d, ($x - $xOut) / 1000, 0.0, $clearD / 1000, 0.035, 1, "Screw hole M2 x$x") }
  $log += engrave $d ([double[]]@(0.019, 0.0, 0.0)) ([double[]]@(0, 0, 1)) "108 A" 4.0 "Part number 108-A"
  $log += [SwBuild]::SetAbs($d)
  $log += "108-A: " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "hip_support_108-A")
  [SwTools]::CloseAll()
  $log += [SwTools]::ExportStlFine($path8, (Join-Path $stlDir "108-A hip support outer leg (print 2).STL"))

  # ---------------- 104-D: thigh with the pivot boss
  $src = Join-Path $np "104-C thigh linkage M2 horn.SLDPRT"; $path4 = Join-Path $np "104-D thigh linkage hip boss.SLDPRT"
  Copy-Item $src $path4 -Force
  $d = [SwTools]::OpenEditable($path4)
  $log += "104-D from 104-C: " + [SwBuild]::Report($d)
  $log += [SwBuild]::DeleteFeature($d, "Part number 104-C")
  $log += [HS]::CutYSide($d, (mm @(-10, -$ribCutZ[0], 10, -$ribCutZ[0], 10, -$ribCutZ[1], -10, -$ribCutZ[1])), 0.0086, -1, "Rib tops cut back")
  $log += [HS]::BossY($d, 0.0, 0.100, $flangeD / 2000, $flangeT / 1000, -1, "Pivot flange")
  $log += [HS]::BossY($d, 0.0, 0.100, $bossD / 2000, $bossLen / 1000, -1, "Pivot journal")
  $log += [HS]::HoleY($d, 0.0, 0.100, 0.006, "Horn screw access bore")
  $log += engrave $d ([double[]]@(0.0, 0.005, 0.0255)) ([double[]]@(1, 0, 0)) "104 D" 4.5 "Part number 104-D"
  $log += "104-D: " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "label_104-D")
  [SwTools]::CloseAll()
  $log += [SwTools]::ExportStlFine($path4, (Join-Path $stlDir "104-D thigh linkage hip boss (print 2).STL"))
} catch { $log += "ERROR: $_ $($_.ScriptStackTrace)" }
finally { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() }
$log | Out-File (Join-Path $PSScriptRoot "build_hip_support_log.txt") -Encoding utf8
$log
