# build_revK_parts.ps1 - stiffer leg links held on BOTH sides of each joint, and supports the links turn freely in
# (2026-11-29, user: "I think the linkages themselves are bending. redesign them so that they are more resistant to
# bending and mate with the supports on the inside and outside. also ... redesign the supports to rotate freely so remove
# the pointed part from them ... make new revs of each part you change and put it in a new rev of the assembly").
#
# Why: standing on one foot the chassis leans 7 deg with the hip AND knee supports fitted (7.3 / 7.1 deg, 2026-11-29),
# as it did with none (7.5). analysis/cad/link_bending.py puts the bending of the links themselves at about 1.0 deg
# (thigh 104-D) + 0.5 deg (shin 105-E) at 0.2 N m: the 5 mm plate at both ends of each link is the soft part. The rest is
# play: a journal 12.0 in a bore 12.3 that is 11.7 mm long can tilt 1.5 deg before the ring carries anything.
#
# What changes (hip coordinates: x out from the midline, y up, z forward; on the robot the thigh's faces are x 57 / 62):
#   104-E thigh  = 104-C +
#     - hip hub rim on the outer face: disc r 19.5, 8 mm tall, with a well r 10.5 for the support's ring (2 mm floor = the
#       old flange), pivot journal 12 x 14 and the 6 mm bore as 104-D;
#     - the channel between the two neck ribs filled (|x| <= 7, 8 mm tall) from z 24 to the hub rim;
#     - knee end: a rail each side of the servo window (|x| 9..19, z -13..30.5, 8 mm tall) and a cross bar z 24..30.5;
#     - INNER BEARING COLLAR on the inboard face around the hip axis: r 17..19.6, 3.8 mm tall (x 57 -> 53.2), slotted
#       2.4 mm wide where the horn pocket's tips are. It runs under the pad of the hip body 106-B / 107-B.
#   105-F shin   = 105-C + the same at its knee hub: rim r 18 (inside the relieved shoulders) with the well, journal and
#       bore on the inboard face, neck filled from z 26, shoulders relieved as 105-E, collar on the outboard face.
#   106-B / 107-B hip bodies = rev A + a bearing pad under the arch: x 51.5..56.4, concave r 19.8 about the hip axis, over
#       the thigh's collar (0.2 mm radial play). Standing on that leg the chassis presses DOWN on the collar's top there
#       while the outer ring lifts the journal: the two bearings are 15 mm apart instead of one ring 11.7 mm long.
#   109-C / 110-C knee bodies = rev B + the foot plate carried 10 mm further down (v -14 -> -24, |w| <= 8) with a bearing
#       pad on it BELOW the knee axis (a 5..10.4, concave r 19.8): at the knee the thigh's side of the joint pushes UP
#       on the shin's collar.
#   108-C support leg = 108-B with a ROUND journal ring (the 45 deg point is gone: it would sweep through the hub rims).
#       Print it lying on its outside face (ring axis upright): the bore comes out round and needs no support.
# Frames as before: thigh / shin part Y 0 = the face with the boss, +Y 5 = the horn pocket face, hub at x 0, z 100;
#   Top Plane sketch coordinates there are (x, -z). Bodies and leg: build_hip_support.ps1 / build_knee_support.ps1.
# -Only 104,105,106,107,108,109,110 builds just those. 105K and 111A (tab 8 mm toward the heel), 105L and 111B (4 mm) only when named. Works in an open SolidWorks or starts a hidden one.
param([string[]]$Only = @())
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$hs = [regex]::Match((Get-Content "$PSScriptRoot\build_hip_support.ps1" -Raw), '(?s)\$hs = @"\r?\n(.*?)\r?\n"@').Groups[1].Value
if (-not $hs) { throw "class HS not found in build_hip_support.ps1" }
$att = @"
public static class Att {
  public static bool Attach() {
    try { SwTools.App = (SldWorks)Marshal.GetActiveObject("SldWorks.Application"); return true; }
    catch { SwTools.Connect(false); return false; }
  }
}
"@
$rk = @"
public static class RK {
  static void DropSketch(ModelDoc2 doc) {
    if (doc.SketchManager.ActiveSketch != null) doc.SketchManager.InsertSketch(true);
    Feature sk = (Feature)doc.FeatureByPositionReverse(0);
    if (sk != null && sk.GetTypeName2() == "ProfileFeature") { doc.ClearSelection2(true); sk.Select2(false, 0); doc.Extension.DeleteSelection2(0); }
    doc.ClearSelection2(true);
  }
  // closed polygon (Top Plane sketch coordinates) added between part Y = y0 and y1, merged into the body that is there.
  // SwBuild.PolyExtrudeM checks the whole body's box, which only works on a new part; this one checks the new feature's
  // own faces (all inside y0..y1, spanning most of it) and that the volume grew.
  static readonly Dictionary<string, int> conv = new Dictionary<string, int>();
  public static string PolyBossY(ModelDoc2 doc, double[] xy, double y0, double y1, string name) {
    double lo = Math.Min(y0, y1), hi = Math.Max(y0, y1); double v0 = HS.Vol(doc); string tried = "";
    bool useOffset = Math.Abs(y0) > 1e-9;
    string key = (useOffset ? "off" : "plane") + Math.Sign(y0) + "|" + Math.Sign(y1 - y0);
    bool known = conv.ContainsKey(key);
    for (int c = known ? conv[key] : 0; c < (known ? conv[key] + 1 : 4); c++) {
      bool dir = (c & 1) == 1, flipStart = (c & 2) == 2;
      if (!useOffset && flipStart) continue;
      doc.ClearSelection2(true);
      if (!doc.Extension.SelectByID2("Top Plane", "PLANE", 0, 0, 0, false, 0, null, 0)) return name + ": no Top Plane";
      doc.SketchManager.InsertSketch(true); doc.SketchManager.AddToDB = true;
      int n = xy.Length / 2;
      for (int i = 0; i < n; i++) { int j = (i + 1) % n; doc.SketchManager.CreateLine(xy[2 * i], xy[2 * i + 1], 0, xy[2 * j], xy[2 * j + 1], 0); }
      doc.SketchManager.AddToDB = false;
      Feature f = (Feature)doc.FeatureManager.FeatureExtrusion3(true, false, dir, (int)swEndConditions_e.swEndCondBlind, 0, hi - lo, 0, false, false, false, false, 0, 0,
        false, false, false, false, true, true, true, useOffset ? (int)swStartConditions_e.swStartOffset : (int)swStartConditions_e.swStartSketchPlane, Math.Abs(y0), flipStart);
      if (f == null) { DropSketch(doc); tried += " c" + c + ":null"; continue; }
      double ymin = 1e9, ymax = -1e9; object[] ff = (object[])f.GetFaces();
      if (ff != null) foreach (object o in ff) { double[] b = (double[])((Face2)o).GetBox(); ymin = Math.Min(ymin, Math.Min(b[1], b[4])); ymax = Math.Max(ymax, Math.Max(b[1], b[4])); }
      double dv = HS.Vol(doc) - v0;                                  // mm3
      // a feature that merges with faces already there shares them, so its face box can reach past y0..y1: the strict
      // test is only asked of the first feature of a kind
      bool strict = ff != null && ff.Length > 0 && ymin > lo - 3e-4 && ymax < hi + 3e-4 && ymax - ymin > 0.5 * (hi - lo);
      if (dv > 1e-3 && (strict || known)) {
        conv[key] = c; f.Name = name; return string.Format("{0}: ok, added {1:F1} mm3 (faces Y {2:F2}..{3:F2}{4})", name, dv, ymin * 1000, ymax * 1000, strict ? "" : ", shared with the body"); }
      tried += string.Format(" c{0}:Y {1:F2}..{2:F2} dv {3:F1}", c, ymin * 1000, ymax * 1000, dv);
      f.Select2(false, 0); doc.Extension.DeleteSelection2((int)swDeleteSelectionOptions_e.swDelete_Absorbed);
    }
    return name + ": FAILED (" + tried + ")";
  }
  // closed polygon (Top Plane sketch coordinates) cut between part Y = yLo and yHi (both on the same side of the Top
  // Plane). Tries the start offset at either end, flipped or not, and both directions; keeps the cut whose faces all lie
  // inside yLo..yHi and that removed material. (SwBuild.PolyCutYOffset only cuts away from the plane toward -Y.)
  public static string PolyCutYBetween(ModelDoc2 doc, double[] xy, double yLo, double yHi, string name) {
    double v0 = HS.Vol(doc); string tried = "";
    for (int c = 0; c < 8; c++) {
      bool dir = (c & 1) == 1, flipStart = (c & 2) == 2; double off = (c & 4) == 4 ? Math.Abs(yHi) : Math.Abs(yLo);
      doc.ClearSelection2(true);
      if (!doc.Extension.SelectByID2("Top Plane", "PLANE", 0, 0, 0, false, 0, null, 0)) return name + ": no Top Plane";
      doc.SketchManager.InsertSketch(true); doc.SketchManager.AddToDB = true;
      int n = xy.Length / 2;
      for (int i = 0; i < n; i++) { int j = (i + 1) % n; doc.SketchManager.CreateLine(xy[2 * i], xy[2 * i + 1], 0, xy[2 * j], xy[2 * j + 1], 0); }
      doc.SketchManager.AddToDB = false;
      Feature f = (Feature)doc.FeatureManager.FeatureCut4(true, false, dir, (int)swEndConditions_e.swEndCondBlind, 0, yHi - yLo, 0,
        false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false, (int)swStartConditions_e.swStartOffset, off, flipStart, false);
      if (f == null) { DropSketch(doc); continue; }
      double ymin = 1e9, ymax = -1e9; object[] ff = (object[])f.GetFaces();
      if (ff != null) foreach (object o in ff) { double[] b = (double[])((Face2)o).GetBox(); ymin = Math.Min(ymin, Math.Min(b[1], b[4])); ymax = Math.Max(ymax, Math.Max(b[1], b[4])); }
      double dv = v0 - HS.Vol(doc);
      if (ff != null && ff.Length > 0 && ymin > yLo - 3e-4 && ymax < yHi + 3e-4 && dv > 1e-3) {
        f.Name = name; return string.Format("{0}: ok, removed {1:F1} mm3 (faces Y {2:F2}..{3:F2})", name, dv, ymin * 1000, ymax * 1000); }
      tried += string.Format(" c{0}:Y {1:F2}..{2:F2} dv {3:F1}", c, ymin * 1000, ymax * 1000, dv);
      f.Select2(false, 0); doc.Extension.DeleteSelection2((int)swDeleteSelectionOptions_e.swDelete_Absorbed);
    }
    return name + ": FAILED (" + tried + ")";
  }
}
"@
$tk = @"
public static class TK {
  static List<SketchPoint> Pts(Sketch s, out double cx, out double cy, out int nseg) {
    var pts = new List<SketchPoint>(); var seen = new HashSet<string>(); cx = 0; cy = 0; int na = 0; nseg = 0;
    object[] segs = (object[])s.GetSketchSegments();
    if (segs == null) return pts;
    foreach (object o in segs) {
      SketchSegment g = (SketchSegment)o; SketchPoint a, b; nseg++;
      if (g.GetType() == (int)swSketchSegments_e.swSketchARC) {
        SketchArc ar = (SketchArc)g; a = (SketchPoint)ar.GetStartPoint2(); b = (SketchPoint)ar.GetEndPoint2();
        SketchPoint c = (SketchPoint)ar.GetCenterPoint2(); cx += c.X; cy += c.Y; na++;
      } else if (g.GetType() == (int)swSketchSegments_e.swSketchLINE) {
        SketchLine ln = (SketchLine)g; a = (SketchPoint)ln.GetStartPoint2(); b = (SketchPoint)ln.GetEndPoint2();
      } else continue;
      foreach (SketchPoint p in new SketchPoint[] { a, b }) { int[] id = (int[])p.GetID(); if (seen.Add(id[0] + ":" + id[1])) pts.Add(p); }
    }
    if (na > 0) { cx /= na; cy /= na; }
    return pts;
  }
  static double Miss(List<SketchPoint> pts, double[] want) {
    double m = 0;
    foreach (SketchPoint p in pts) {       // every point must sit on one of the wanted positions
      double best = 1e9;
      for (int i = 0; i < want.Length; i += 2) best = Math.Min(best, Math.Sqrt((p.X - want[i]) * (p.X - want[i]) + (p.Y - want[i + 1]) * (p.Y - want[i + 1])));
      m = Math.Max(m, best);
    }
    return m;
  }
  // Turns the sketch of feature "Rocker tab" about its arcs' centre so that the tab moves arcM along the sole toward
  // sketch +X (= part +x; negative = toward -x). The tab keeps its radius, thickness and length.
  public static string ShiftTab(ModelDoc2 doc, double arcM, double R) {
    Feature f = (Feature)((PartDoc)doc).FeatureByName("Rocker tab");
    if (f == null) return "Tab shift: FAILED (no feature Rocker tab)";
    Feature sk = (Feature)f.GetFirstSubFeature();
    while (sk != null && sk.GetTypeName2() != "ProfileFeature") sk = (Feature)sk.GetNextSubFeature();
    if (sk == null) return "Tab shift: FAILED (no sketch under Rocker tab)";
    Sketch s = (Sketch)sk.GetSpecificFeature2();
    doc.ClearSelection2(true); sk.Select2(false, 0); doc.EditSketch();
    double cx, cy; int n0; List<SketchPoint> pts = Pts(s, out cx, out cy, out n0);
    if (pts.Count < 4) { doc.SketchManager.InsertSketch(true); return "Tab shift: FAILED (sketch has " + pts.Count + " points)"; }
    double mx = 0, my = 0; foreach (SketchPoint p in pts) { mx += p.X; my += p.Y; } mx /= pts.Count; my /= pts.Count;
    double th = -(arcM / R) * Math.Sign(my - cy);
    double[] want = new double[2 * pts.Count]; double c = Math.Cos(th), sn = Math.Sin(th);
    for (int i = 0; i < pts.Count; i++) { double vx = pts[i].X - cx, vy = pts[i].Y - cy; want[2 * i] = cx + vx * c - vy * sn; want[2 * i + 1] = cy + vx * sn + vy * c; }
    string how = "RotateOrCopy";
    string was = string.Format("centre ({0:F2}, {1:F2}) mm, points x {2:F2}..{3:F2}", cx * 1000, cy * 1000, Lo(pts) * 1000, Hi(pts) * 1000);
    doc.ClearSelection2(true);
    foreach (object o in (object[])s.GetSketchSegments()) ((SketchSegment)o).Select4(true, null);
    try { doc.Extension.RotateOrCopy(false, 1, false, cx, cy, 0, 0, 0, 1, th); } catch (Exception e) { how = "RotateOrCopy threw " + e.Message; }
    double cx2, cy2; int n1; List<SketchPoint> p2 = Pts(s, out cx2, out cy2, out n1);
    double miss = Miss(p2, want);
    if (n1 != n0 || miss > 2e-6) {
      how += string.Format(" missed by {0:F3} mm ({1} segments, were {2}); SetCoords", miss * 1000, n1, n0);
      if (n1 != n0) { doc.SketchManager.InsertSketch(true); return "Tab shift: FAILED (" + how + ")"; }
      // put every point on the wanted position nearest to where the first try left it, measured from its ORIGINAL place:
      // the list order is the same as before (same segments, same ids), so index i still is point i
      for (int i = 0; i < p2.Count && i < pts.Count; i++) p2[i].SetCoords(want[2 * i], want[2 * i + 1], 0);
      p2 = Pts(s, out cx2, out cy2, out n1); miss = Miss(p2, want);
    }
    double dc = Math.Sqrt((cx2 - cx) * (cx2 - cx) + (cy2 - cy) * (cy2 - cy));
    string now = string.Format("points x {0:F2}..{1:F2}, centre moved {2:F3} mm, worst point miss {3:F4} mm", Lo(p2) * 1000, Hi(p2) * 1000, dc * 1000, miss * 1000);
    doc.SketchManager.InsertSketch(true); doc.ClearSelection2(true); doc.ForceRebuild3(false);
    string errs = "";
    Feature x = (Feature)doc.FirstFeature();
    while (x != null) { bool w; int e = x.GetErrorCode2(out w); if (e != 0 && !w) errs += x.Name + " (" + e + ") "; x = (Feature)x.GetNextFeature(); }
    bool bad = miss > 2e-6 || dc > 2e-6 || errs != "";
    return "Tab shift " + (arcM * 1000).ToString("F1") + " mm: " + (bad ? "FAILED" : "ok") + " by " + how + " | was " + was + " | now " + now + (errs != "" ? " | feature errors: " + errs : " | no feature errors");
  }
  static double Lo(List<SketchPoint> p) { double m = 1e9; foreach (SketchPoint q in p) m = Math.Min(m, q.X); return m; }
  static double Hi(List<SketchPoint> p) { double m = -1e9; foreach (SketchPoint q in p) m = Math.Max(m, q.X); return m; }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '') + "`n" + $hs + "`n" + $att + "`n" + $rk + "`n" + $tk) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$stlDir = Join-Path $root "STL for printing"
function mm([double[]]$v) { ,[double[]]($v | ForEach-Object { $_ / 1000.0 }) }
function rect([double]$y0, [double]$y1, [double]$z0, [double]$z1, [int]$zs) { mm @($y0, ($zs * $z0), $y1, ($zs * $z0), $y1, ($zs * $z1), $y0, ($zs * $z1)) }
# links: rectangle x0..x1 by z0..z1 (part coordinates) as Top Plane sketch points (x, -z)
function lrect([double]$x0, [double]$x1, [double]$z0, [double]$z1) { mm @($x0, (-$z0), $x1, (-$z0), $x1, (-$z1), $x0, (-$z1)) }
# links: disc of radius r about the hub (x 0, part z = zc), 3 deg steps
function disc([double]$zc, [double]$r) {
  $p = New-Object System.Collections.Generic.List[double]
  for ($a = 0; $a -lt 360; $a += 3) { $t = $a * [Math]::PI / 180; $p.Add($r * [Math]::Cos($t) / 1000); $p.Add((-$zc + $r * [Math]::Sin($t)) / 1000) }
  ,$p.ToArray()
}
function engrave($d, [double[]]$face, [double[]]$dir, [string]$text, [double]$h, [string]$name) {
  $r = [SwBuild]::EngraveText($d, $face, $dir, $text, $h / 1000.0, 0.0006, $name)
  $m = [regex]::Match($r, 'sketch x axis = model \(([-\d.]+), ([-\d.]+), ([-\d.]+)\)')
  if ($m.Success) { $ax = [double[]]@([double]$m.Groups[1].Value, [double]$m.Groups[2].Value, [double]$m.Groups[3].Value)
    $r = $r + " | retry: " + [SwBuild]::EngraveText($d, $face, $ax, $text, $h / 1000.0, 0.0006, $name) }
  $r
}
function want([string]$n) { $Only.Count -eq 0 -or ($Only -contains $n) }
$log = @("build_revK_parts $(Get-Date -Format s)  only: $($Only -join ',')")
function failed([string]$what) { if ($script:log | Where-Object { $_ -match 'FAILED|no Top Plane|zero height' }) { throw "a feature failed on $what" } }

# ---------------- dimensions (mm)
$ribH = 8.0                                                          # height of everything added on the boss face (as the neck ribs)
$wellR = 10.5; $floorT = 2.0                                         # well for the support's ring (r 9.5), floor = the old flange
$bossD = 12.0; $bossLen = 14.0
$colRi = 17.0; $colRo = 19.6; $colH = 3.8; $slotW = 1.2              # inner bearing collar on the pocket face (Y 5 .. 8.8)
$padR = 19.8; $padEnd = 10.4                                         # bearing pads on the bodies: 0.2 mm radial play, to 10.4 mm from the mounting face
# hip bodies (build_hip_support.ps1)
$xWall = 46.0; $footT = 5.0; $tabPocket = 2.1; $upT = 5.5; $archEnd = 62.0
$footY = @(-8.0, 13.9); $footZ = @(-24.5, 14.0); $winY = 6.6; $winZ = @(-17.3, 6.5); $tabZ = @(-22.4, 11.6)
$tabHoleZ = @(9.07, -19.93); $tabHoleD = 2.4; $upY = @(6.6, 27.5); $archY = @(22.5, 27.5); $colZ = @(-9.5, 14.0)
$jointX = @(53.5, 59.0); $pilotD = 1.8; $clearD = 2.4
# outer leg (build_108B.ps1)
$xOut = 76.0; $tongT = 3.0; $legT = 5.0; $legY0 = 8.0; $ringR = 9.5; $ringX0 = 64.3; $boreD = 12.3; $halfW = 13.44
# knee bodies (build_knee_support.ps1); "z" = minus v
$kColZ = @(-24.5, 4.0); $archLen = 16.0; $archCh = 2.0; $jointA = @(7.5, 13.0); $kExtZ = @(14.0, 24.0); $kExtY = 8.0

$own = -not [Att]::Attach(); $log += $(if ($own) { "started a hidden SolidWorks" } else { "working in the SolidWorks that is open (nothing hidden or closed)" })
try {
  # =============================================================== links
  $links = @(
    @{ n = "104"; src = "104-C thigh linkage M2 horn"; file = "104-E thigh linkage stiff hubs"; old = "Part number 104-C"; text = "104 E"; rimR = 19.5; neckZ0 = 24.0
       lab = [double[]]@(0.0, 0.005, 0.0255); labH = 4.5 },
    # 104-F (2026-11-29, user: "remove the bottom part from 104E so i can print it with the part number touching the print
    # bed. Also ... slightly cut down on material while keeping the function of being deformation resistant"):
    #   = 104-E WITHOUT the bearing collar (the inboard face is flat again and goes on the bed, no supports), and lighter:
    #   the hub rim is an outer wall (r 16.5..19.5) and a wall round the ring well (r 10.5..13) joined by the spine
    #   |x| <= 7.5, with a pocket each side; the neck gets one centre rib (|x| <= 2.5) between its two edge ribs instead
    #   of a full fill; the knee-end rails are 5 mm wide (|x| 14..19) instead of 10. Build with -Only 104F.
    @{ n = "104F"; src = "104-C thigh linkage M2 horn"; file = "104-F thigh linkage flat face light"; old = "Part number 104-C"; text = "104 F"; rimR = 19.5; neckZ0 = 24.0
       lab = [double[]]@(0.0, 0.005, 0.0255); labH = 4.5; light = $true; noCollar = $true },
    # 104-G / 105-G (2026-11-29, user: "just make it so that I can put the plastic insert in the part. Also cut a 7.6mm
    # hole where the parts meet the horn. I have needed to drill that in on the printed parts before"):
    #   - a 7.6 mm hole at the hub from the pocket face through the plate and the well's floor (part Y 5 .. -2), for the
    #     horn's hub (the pocket there was 7.2 mm, the hole 6 mm). The journal keeps its 6 mm bore beyond that.
    #   - 105-G: the collar's two slots are 4.8 mm wide instead of 2.4. The horn pocket is 3.7 to 4.0 mm wide where the
    #     collar crosses it (measured on 105-C), so with the 2.4 mm slots of 105-F and 104-E THE HORN COULD NOT BE PUT IN.
    #   104-G = 104-F + the hole. 105-G = 105-F + the hole + the wide slots. Build with -Only 104G,105G.
    @{ n = "104G"; src = "104-C thigh linkage M2 horn"; file = "104-G thigh linkage flat face horn hole"; old = "Part number 104-C"; text = "104 G"; rimR = 19.5; neckZ0 = 24.0
       lab = [double[]]@(0.0, 0.005, 0.0255); labH = 4.5; light = $true; noCollar = $true; hornD = 7.6 },
    # 104-H / 105-H (2026-11-29 evening, user with a photo of the printed 104-G: "Connect the bars on the thigh linkage 104G
    # all the way down to prevent deformation, also weight relief 105G in the same way you did for 104G while keeping a
    # line to resist deformation"):
    #   104-H = 104-G + the neck's two outer bars carried on below the cross bar, down both sides of the servo window to
    #           the end of the part (|x| 7..9.5, z -14..30.5, 8 mm tall). On 104-G the three neck bars stopped at the cross
    #           bar and the knee end hung on that bar and the two outer rails.
    #   105-H = 105-G lightened as 104-F was: the hub rim as an outer wall and a wall round the ring well joined by a spine,
    #           with a pocket each side (r 13..15 here: the shin's rim is r 18), and one centre rib in the neck instead of
    #           the full fill. Build with -Only 104H,105H.
    @{ n = "104H"; src = "104-C thigh linkage M2 horn"; file = "104-H thigh linkage bars to the knee end"; old = "Part number 104-C"; text = "104 H"; rimR = 19.5; neckZ0 = 24.0
       lab = [double[]]@(0.0, 0.005, 0.0255); labH = 4.5; light = $true; noCollar = $true; hornD = 7.6; kneeBars = $true },
    @{ n = "105H"; src = "105-C shin and foot M2 horn"; file = "105-H shin and foot light hub"; old = "Part number 105-C"; text = "105 H"; rimR = 18.0; neckZ0 = 26.0
       lab = [double[]]@(0.0, 0.015, 0.0075); labH = 5.0; hornD = 7.6; slotW = 2.4; light = $true },
    # 105-J (2026-11-29 late, user: "alter 105H so it keeps a continuous line through the part so it doesnt deform"):
    #   = 105-H with the neck's centre rib carried on DOWN INTO THE FOOT (from z 26 to z 6: on 105-H it stopped where the
    #   foot's gusset comes to a point, and the gusset is only a few mm tall there) and 7 mm wide instead of 5. One bar now
    #   runs from inside the foot through the neck into the hub's spine. (No rev I: the letter is skipped, as on the chassis.)
    # 104-J (2026-11-29 late, user: "same thing with 104H there is still a gap where i pointed out"): the neck's two outer
    #   bars (|x| 5.4..7, from the original part) end at z 32 and the cross bar at z 30.5: 1.5 mm with only the plate and the
    #   centre rib between them, and the bars carried down in rev H (|x| 7..9.5) do not line up with them. 104-J = 104-H +
    #   a block that joins them: |x| <= 9.5 at z 28, narrowing to |x| <= 7.2 at z 34, 8 mm tall, so each outer bar runs
    #   unbroken from the hub to the knee end.
    @{ n = "104J"; src = "104-C thigh linkage M2 horn"; file = "104-J thigh linkage unbroken bars"; old = "Part number 104-C"; text = "104 J"; rimR = 19.5; neckZ0 = 24.0
       lab = [double[]]@(0.0, 0.005, 0.0255); labH = 4.5; light = $true; noCollar = $true; hornD = 7.6; kneeBars = $true; bridge = $true },
    @{ n = "105J"; src = "105-C shin and foot M2 horn"; file = "105-J shin and foot continuous bar"; old = "Part number 105-C"; text = "105 J"; rimR = 18.0; neckZ0 = 6.0
       lab = [double[]]@(0.0, 0.015, 0.0075); labH = 5.0; hornD = 7.6; slotW = 2.4; light = $true; ribW = 3.5; hubBridge = $true },
    @{ n = "105G"; src = "105-C shin and foot M2 horn"; file = "105-G shin and foot horn hole wide slots"; old = "Part number 105-C"; text = "105 G"; rimR = 18.0; neckZ0 = 26.0
       lab = [double[]]@(0.0, 0.015, 0.0075); labH = 5.0; hornD = 7.6; slotW = 2.4 },
    @{ n = "105"; src = "105-C shin and foot M2 horn"; file = "105-F shin and foot stiff hub"; old = "Part number 105-C"; text = "105 F"; rimR = 18.0; neckZ0 = 26.0
       lab = [double[]]@(0.0, 0.015, 0.0075); labH = 5.0 })
  foreach ($L in $links) {
    if (-not (want $L.n)) { continue }
    $path = Join-Path $np "$($L.file).SLDPRT"; if (Test-Path $path) { Remove-Item $path -Force }     # this script's own output
    Copy-Item (Join-Path $np "$($L.src).SLDPRT") $path -Force
    $d = [SwTools]::OpenEditable($path)
    $log += "$($L.text) from $($L.src): " + [SwBuild]::Report($d); $v0 = [HS]::Vol($d)
    $log += [SwBuild]::DeleteFeature($d, $L.old)
    if ($L.n -like "105*") {                                             # shoulders relieved as 105-E, before anything round is added
      foreach ($sx in 1, -1) {
        $poly = mm @(($sx * 20.0), -100.0, ($sx * 21.0), -100.0, ($sx * 21.0), -86.0, ($sx * 20.1), -86.0, ($sx * 18.1), -88.0, ($sx * 18.1), -98.1)
        $log += [HS]::PolyCutThroughY($d, $poly, "Shoulder relief $(if ($sx -gt 0) { '+x' } else { '-x' })")
      }
    }
    # --- boss face (Y 0 .. -8)
    $log += [RK]::PolyBossY($d, (disc 100.0 $L.rimR), 0.0, -$ribH / 1000, "Hub rim")
    $nw = if ($L.ribW) { $L.ribW } elseif ($L.light) { 2.5 } else { 7.0 }
    $log += [RK]::PolyBossY($d, (lrect (-$nw) $nw $L.neckZ0 84.0), 0.0, -$ribH / 1000, $(if ($L.light) { "Neck centre rib" } else { "Neck fill" }))
    if ($L.hubBridge) {      # the shin's two outer neck bars end near z 77 and the hub rim starts at z 83: joined (105-J)
      $log += [RK]::PolyBossY($d, (lrect -7.2 7.2 74.0 85.0), 0.0, -$ribH / 1000, "Neck bars joined to the hub rim")
    }
    if ($L.n -like "104*") {
      foreach ($sx in 1, -1) {
        $rail = mm @(($sx * 9.0), 13.0, ($sx * 15.0), 13.0, ($sx * 19.0), 6.0, ($sx * 19.0), -30.5, ($sx * 9.0), -30.5)   # (x, -z): z -13 .. 30.5
        if ($L.light) { $rail = mm @(($sx * 14.0), 10.0, ($sx * 17.0), 10.0, ($sx * 19.0), 5.0, ($sx * 19.0), -30.5, ($sx * 14.0), -30.5) }   # z -10 .. 30.5, 5 mm wide
        $log += [RK]::PolyBossY($d, $rail, 0.0, -$ribH / 1000, "Knee end rail $(if ($sx -gt 0) { '+x' } else { '-x' })")
      }
      $log += [RK]::PolyBossY($d, (lrect -19.0 19.0 24.0 30.5), 0.0, -$ribH / 1000, "Knee end cross bar")
      if ($L.bridge) {                                                   # (x, -z): z 28 .. 34, narrowing with the plate's neck
        $log += [RK]::PolyBossY($d, (mm @(-9.5, -28.0, 9.5, -28.0, 9.5, -30.5, 7.2, -34.0, -7.2, -34.0, -9.5, -30.5)), 0.0, -$ribH / 1000, "Neck bars joined to the cross bar")
      }
      if ($L.kneeBars) {
        foreach ($sx in 1, -1) {
          $x0 = [Math]::Min($sx * 7.0, $sx * 9.5); $x1 = [Math]::Max($sx * 7.0, $sx * 9.5)
          $log += [RK]::PolyBossY($d, (lrect $x0 $x1 -14.0 24.5), 0.0, -$ribH / 1000, "Neck bar carried down $(if ($sx -gt 0) { '+x' } else { '-x' })")
        }
      }
    }
    $v1 = [HS]::Vol($d)
    $log += [SwBuild]::PolyCutYOffset($d, (disc 100.0 $wellR), -$ribH / 1000, -$floorT / 1000, "Ring well")
    $vWell = $v1 - [HS]::Vol($d); $expWell = [Math]::PI * $wellR * $wellR * ($ribH - $floorT)
    $log += "$($L.text): ring well removed $('{0:F0}' -f $vWell) mm3 (a full well would be $('{0:F0}' -f $expWell))"
    if ([Math]::Abs($vWell - $expWell) -gt 0.03 * $expWell) { throw "ring well volume is wrong on $($L.text)" }
    if ($L.light) {
      $vp = [HS]::Vol($d)
      foreach ($sx in 1, -1) {                                             # crescent r 13..16.5 beside the spine |x| <= 7.5, down to the plate
        $pk = New-Object System.Collections.Generic.List[double]
        $ro = $L.rimR - 3.0                                               # 16.5 on the thigh, 15.0 on the shin
        $a1 = [Math]::Acos(7.5 / $ro) * 180 / [Math]::PI; $a2 = [Math]::Acos(7.5 / 13.0) * 180 / [Math]::PI
        for ($a = -$a1; $a -le $a1 + 1e-9; $a += $a1 / 12) { $t = $a * [Math]::PI / 180; $pk.Add($sx * $ro * [Math]::Cos($t) / 1000); $pk.Add((-100.0 + $ro * [Math]::Sin($t)) / 1000) }
        for ($a = $a2; $a -ge -$a2 - 1e-9; $a -= $a2 / 12) { $t = $a * [Math]::PI / 180; $pk.Add($sx * 13.0 * [Math]::Cos($t) / 1000); $pk.Add((-100.0 + 13.0 * [Math]::Sin($t)) / 1000) }
        $log += [HS]::CutYSide($d, $pk.ToArray(), $ribH / 1000, -1, "Hub rim pocket $(if ($sx -gt 0) { '+x' } else { '-x' })")
      }
      $log += "$($L.text): the two hub rim pockets removed $('{0:F0}' -f ($vp - [HS]::Vol($d))) mm3"
    }
    # the two horn-arm screws (M2 x 8, heads on this face 13.5 mm from the axis) sit under the rim: a 6.6 mm access hole
    # over each, open to the ring well (found by the interference check of assembly rev K)
    foreach ($dz in 13.5, -13.5) {
      $acc = New-Object System.Collections.Generic.List[double]
      for ($a = 0; $a -lt 360; $a += 10) { $t = $a * [Math]::PI / 180; $acc.Add(3.3 * [Math]::Cos($t) / 1000); $acc.Add((-(100.0 + $dz) + 3.3 * [Math]::Sin($t)) / 1000) }   # r 3.3: it must overlap the well (r 3.0 only touches it, and a cut that leaves a zero-thickness edge fails)
      $log += [HS]::CutYSide($d, $acc.ToArray(), $ribH / 1000, -1, "Horn screw access $dz")
    }
    $log += [HS]::BossY($d, 0.0, 0.100, $bossD / 2000, $bossLen / 1000, -1, "Pivot journal")
    $log += [HS]::HoleY($d, 0.0, 0.100, 0.006, "Horn screw access bore")
    # --- pocket face (Y 5 .. 8.8): the inner bearing collar
    $v2 = [HS]::Vol($d); $sw = if ($L.slotW) { $L.slotW } else { $slotW }
    if (-not $L.noCollar) {
    $log += [RK]::PolyBossY($d, (disc 100.0 $colRo), 0.005, (5.0 + $colH) / 1000, "Collar disc")
    $log += [RK]::PolyCutYBetween($d, (disc 100.0 $colRi), 0.005, (5.0 + $colH) / 1000, "Collar inside")
    $log += [RK]::PolyCutYBetween($d, (lrect (-$sw) $sw (100.0 + $colRi - 0.5) (100.0 + $colRo + 0.5)), 0.005, (5.0 + $colH) / 1000, "Collar slot, pocket tip up")
    $log += [RK]::PolyCutYBetween($d, (lrect (-$sw) $sw (100.0 - $colRo - 0.5) (100.0 - $colRi + 0.5)), 0.005, (5.0 + $colH) / 1000, "Collar slot, pocket tip down")
    $vCol = [HS]::Vol($d) - $v2
    $expCol = ([Math]::PI * ($colRo * $colRo - $colRi * $colRi) - 2 * 2 * $sw * ($colRo - $colRi)) * $colH
    $log += "$($L.text): collar added $('{0:F0}' -f $vCol) mm3 (expected about $('{0:F0}' -f $expCol))"
    if ([Math]::Abs($vCol - $expCol) -gt 0.05 * $expCol) { throw "collar volume is wrong on $($L.text)" }
    } else { $log += "$($L.text): no bearing collar: the inboard face is flat (print it on that face)" }
    if ($L.hornD) {
      $vh = [HS]::Vol($d); $hh = New-Object System.Collections.Generic.List[double]
      for ($a = 0; $a -lt 360; $a += 6) { $t = $a * [Math]::PI / 180; $hh.Add($L.hornD / 2 * [Math]::Cos($t) / 1000); $hh.Add((-100.0 + $L.hornD / 2 * [Math]::Sin($t)) / 1000) }
      $log += [SwBuild]::PolyCutY($d, $hh.ToArray(), -$floorT / 1000, 0.0052, "Horn hub hole $($L.hornD) mm")
      $log += "$($L.text): horn hub hole removed $('{0:F0}' -f ($vh - [HS]::Vol($d))) mm3 (7.6 mm through 7 mm, less the 7.2 mm pocket and the 6 mm bore that were there: about 60 to 120)"
    }
    $log += engrave $d $L.lab ([double[]]@(1, 0, 0)) $L.text $L.labH "Part number $($L.text -replace ' ', '-')"
    failed $L.text
    $log += "$($L.text): " + [SwBuild]::Report($d) + " | added in all $('{0:F2}' -f (([HS]::Vol($d) - $v0) / 1000)) cm3; expected box y[-14.0,8.8]"
    $log += [SwBuild]::Save($d)
    $log += [SwTools]::ExportViews($d, $np, "label_$($L.text -replace ' ', '-')")
    [SwBuild]::Close($d)
    $log += [SwTools]::ExportStlFine($path, (Join-Path $stlDir "$($L.file) (print $(if ($L.n -in '104F', '104G') { 2 } elseif ($L.n -in '104H', '104J') { 3 } else { 1 })).STL"))
  }

  # =============================================================== shins with the foot tab moved toward the heel
  # 105-K / 111-A (2026-11-30). Sim batches v1 / v2 (docs/claude_notes/abc-biped-cad-state.md): while one foot is in the
  # air the standing foot's contact sits in the HEEL half of its sole and every lift starts 2.8 mm from the rear end of
  # the tab; with the tab 8 mm toward the heel and 8 mm planned lean the walk survives knee zero errors of 3 deg both
  # ways. = 105-J with the sketch of feature "Rocker tab" turned 2.29 deg about the sole's centre (8 mm of arc at R 200).
  # ONE shin part cannot do both legs any more: the same part is used on both sides turned half a turn about the
  # vertical (assembly_transforms.json), so part +x is forward on the left leg and backward on the right.
  #   105-K = LEFT shin, tab toward part -x.     111-A = RIGHT shin, tab toward part +x.
  # Built only when asked for: -Only 105K,111A. 105-J stays as it is (the robot's shins until these are printed and tried).
  $heel = @(
    @{ n = "105K"; file = "105-K shin and foot left tab 8 mm to heel"; stl = "105-K shin and foot tab 8 mm to heel"; text = "105 K"; shift = -8.0 },
    @{ n = "111A"; file = "111-A shin and foot right tab 8 mm to heel"; stl = "111-A shin and foot right tab 8 mm to heel"; text = "111 A"; shift = 8.0 },
    # 2026-12-02: the same with 4 mm. Robot recordings of 2026-12-01: on one leg the contact sits at -4 to -8 mm on the sole and the
    # backward falls are the contact leaving the tab's rear end (-22.9); 4 mm centres the tab (-26.9..+14.7) on where the robot holds
    # and keeps the front end ahead of where the sim (and a robot brought to the planned posture) holds (+6..+14). Sim: run_tab_shift.ps1.
    @{ n = "105L"; file = "105-L shin and foot left tab 4 mm to heel"; stl = "105-L shin and foot left tab 4 mm to heel"; text = "105 L"; shift = -4.0 },
    @{ n = "111B"; file = "111-B shin and foot right tab 4 mm to heel"; stl = "111-B shin and foot right tab 4 mm to heel"; text = "111 B"; shift = 4.0 })
  foreach ($K in $heel) {
    if (-not ($Only -contains $K.n)) { continue }
    $path = Join-Path $np "$($K.file).SLDPRT"; if (Test-Path $path) { Remove-Item $path -Force }     # this script's own output
    Copy-Item (Join-Path $np "105-J shin and foot continuous bar.SLDPRT") $path -Force
    $d = [SwTools]::OpenEditable($path)
    $log += "$($K.text) from 105-J: " + [SwBuild]::Report($d); $v0 = [HS]::Vol($d)
    $log += [TK]::ShiftTab($d, $K.shift / 1000, 0.200)
    $log += [SwBuild]::DeleteFeature($d, "Part number 105-J")
    $log += engrave $d ([double[]]@(0.0, 0.015, 0.0075)) ([double[]]@(1, 0, 0)) $K.text 5.0 "Part number $($K.text -replace ' ', '-')"
    failed $K.text
    $dv = [HS]::Vol($d) - $v0
    $log += "$($K.text): " + [SwBuild]::Report($d) + " | volume change against 105-J $('{0:F1}' -f $dv) mm3 (the tab only moves: expect a few mm3)"
    if ([Math]::Abs($dv) -gt 150) { throw "volume changed by $dv mm3 on $($K.text)" }
    $log += [SwBuild]::Save($d)
    $log += [SwTools]::ExportViews($d, $np, "label_$($K.text -replace ' ', '-')")
    [SwBuild]::Close($d)
    $log += [SwTools]::ExportStlFine($path, (Join-Path $stlDir "$($K.stl) (print 1).STL"))
  }

  # =============================================================== hip bodies 106-B / 107-B
  # 106-C / 107-C (2026-11-29, user: "Yes, make the 106-C and 107-C hip bodies"): rev B + a second pad under the arch,
  #   x 56.4..62, concave r 20.2 about the hip axis, over the ROUND TOP OF THE THIGH PLATE itself (r 20, 0.2 mm play).
  #   Thigh 104-F has no collar (it prints on its flat inboard face), so rev B's pad has nothing to run on; this pad gives
  #   that thigh its inside bearing back. It also fits 104-E (collar under the first pad, plate under the second).
  #   The second pad stops at z +10 (the first runs to +14): swung 60 deg forward, the plate's straight edge below the
  #   round top would otherwise meet its front corner. Build with -Only 106C,107C.
  foreach ($b in @(@{ n = "106"; num = "106-B"; file = "106-B hip support body left"; text = "106 B"; zs = -1 }, @{ n = "107"; num = "107-B"; file = "107-B hip support body right"; text = "107 B"; zs = 1 },
                   @{ n = "106C"; num = "106-C"; file = "106-C hip support body left"; text = "106 C"; zs = -1; outer = $true }, @{ n = "107C"; num = "107-C"; file = "107-C hip support body right"; text = "107 C"; zs = 1; outer = $true })) {
    if (-not (want $b.n)) { continue }
    $path = Join-Path $np "$($b.file).SLDPRT"; $zs = $b.zs; $zm = -$zs
    if (Test-Path $path) { Remove-Item $path -Force }
    $log += [SwBuild]::NewPartFile($path); $d = [SwTools]::OpenEditable($path)
    $log += [SwBuild]::PolyExtrudeM($d, (rect $footY[0] $footY[1] $footZ[0] $footZ[1] $zs), 0.0, -$footT / 1000, "Foot plate", $true)
    $log += [SwBuild]::PolyExtrudeM($d, (rect $upY[0] $upY[1] $colZ[0] $colZ[1] $zs), 0.0, -$upT / 1000, "Upright", $true)
    $log += [SwBuild]::PolyExtrudeM($d, (rect $archY[0] $archY[1] $colZ[0] $colZ[1] $zs), 0.0, -($archEnd - $xWall) / 1000, "Arch", $true)
    $log += [SwBuild]::PolyCutY($d, (rect (-$winY) $winY $tabZ[0] $winZ[0] $zs), -$tabPocket / 1000, 0.001, "Tab pocket rear")
    $log += [SwBuild]::PolyCutY($d, (rect (-$winY) $winY $winZ[1] $tabZ[1] $zs), -$tabPocket / 1000, 0.001, "Tab pocket front")
    $log += [HS]::PolyCutThroughY($d, (rect (-$winY) $winY $winZ[0] $winZ[1] $zs), "Servo case window")
    foreach ($z in $tabHoleZ) { $log += [HS]::HoleY($d, 0.0, $zm * $z / 1000, $tabHoleD / 1000, "Tab screw hole M2 z$z") }
    foreach ($x in $jointX) { $log += [HS]::HoleX($d, ($xWall - $x) / 1000, 0.0, $pilotD / 1000, 0.035, 1, "Pilot hole M2 x$x") }
    $vA = [HS]::Vol($d)
    # the pad, after the pilot holes so they do not open into the bearing face: between the arc r 19.8 and the arch
    $pad = New-Object System.Collections.Generic.List[double]
    for ($z = $colZ[1]; $z -ge $colZ[0] - 1e-9; $z -= 0.5) { $pad.Add([Math]::Sqrt($padR * $padR - $z * $z) / 1000); $pad.Add($zs * $z / 1000) }
    $pad.Add(($archY[0]) / 1000); $pad.Add($zs * $colZ[0] / 1000); $pad.Add(($archY[0]) / 1000); $pad.Add($zs * $colZ[1] / 1000)
    $log += [SwBuild]::PolyExtrudeM($d, $pad.ToArray(), 0.0, -$padEnd / 1000, "Inner bearing pad", $true)
    $vPad = [HS]::Vol($d) - $vA
    $log += "$($b.num): pad added $('{0:F0}' -f $vPad) mm3 beyond rev A (rev A is this part without the pad)"
    if ($vPad -lt 150 -or $vPad -gt 700) { throw "pad volume is wrong on $($b.num)" }
    if ($b.outer) {
      $vB2 = [HS]::Vol($d); $r2 = 20.2; $zF = 10.0
      $pad2 = New-Object System.Collections.Generic.List[double]
      for ($z = $zF; $z -ge $colZ[0] - 1e-9; $z -= 0.5) { $pad2.Add([Math]::Sqrt($r2 * $r2 - $z * $z) / 1000); $pad2.Add($zs * $z / 1000) }
      $pad2.Add(($archY[0]) / 1000); $pad2.Add($zs * $colZ[0] / 1000); $pad2.Add(($archY[0]) / 1000); $pad2.Add($zs * $zF / 1000)
      # from the wall to the end of the arch: up to x 56.4 it lies inside the upright and the first pad
      $log += [SwBuild]::PolyExtrudeM($d, $pad2.ToArray(), 0.0, -($archEnd - $xWall) / 1000, "Bearing pad over the thigh plate", $true)
      $vPad2 = [HS]::Vol($d) - $vB2
      $log += "$($b.num): second pad added $('{0:F0}' -f $vPad2) mm3 beyond rev B (x 56.4..62, about 5.6 mm x 19.5 mm x 2.6 mm)"
      if ($vPad2 -lt 120 -or $vPad2 -gt 420) { throw "second pad volume is wrong on $($b.num)" }
    }
    $log += engrave $d ([double[]]@(0.0115, (-$upT / 1000), ($zm * 0.00225))) ([double[]]@(0, 0, 1)) $b.text 4.0 "Part number $($b.num)"
    failed $b.num
    $log += [SwBuild]::SetAbs($d)
    $log += "$($b.num): " + [SwBuild]::Report($d) + " | expected box x[-8.0,27.5] y[-16.0,0.0]"
    $log += [SwBuild]::Save($d)
    $log += [SwTools]::ExportViews($d, $np, "hip_support_$($b.num)")
    [SwBuild]::Close($d)
    $log += [SwTools]::ExportStlFine($path, (Join-Path $stlDir "$($b.file) (print 1).STL"))
  }

  # =============================================================== support leg 108-C (round ring)
  if (want "108") {
    $file = "108-C support leg round ring"; $path = Join-Path $np "$file.SLDPRT"
    if (Test-Path $path) { Remove-Item $path -Force }
    $log += [SwBuild]::NewPartFile($path); $d = [SwTools]::OpenEditable($path)
    $log += [SwBuild]::PolyExtrudeM($d, (rect $archY[1] ($archY[1] + $tongT) (-$halfW) $halfW 1), 0.0, -($xOut - $xWall) / 1000, "Tongue", $true)
    $log += [SwBuild]::PolyExtrudeM($d, (rect $legY0 ($archY[1] + $tongT) (-$halfW) $halfW 1), 0.0, -$legT / 1000, "Leg plate", $true)
    $ring = New-Object System.Collections.Generic.List[double]
    for ($a = 0; $a -lt 360; $a += 3) { $t = $a * [Math]::PI / 180; $ring.Add($ringR * [Math]::Sin($t) / 1000); $ring.Add($ringR * [Math]::Cos($t) / 1000) }
    $log += [SwBuild]::PolyExtrudeM($d, $ring.ToArray(), 0.0, -($xOut - $ringX0) / 1000, "Journal ring, round", $true)
    $log += [HS]::HoleY($d, 0.0, 0.0, $boreD / 1000, "Journal bore")
    foreach ($x in $jointX) { $log += [HS]::HoleX($d, ($x - $xOut) / 1000, 0.0, $clearD / 1000, 0.035, 1, "Screw hole M2 x$x") }
    $log += engrave $d ([double[]]@(0.019, 0.0, 0.0)) ([double[]]@(0, 0, 1)) "108 C" 4.0 "Part number 108-C"
    failed "108-C"
    $log += [SwBuild]::SetAbs($d)
    $rep = [SwBuild]::Report($d)
    $log += "108-C: $rep | expected: 108-B (7.10 cm3) less the ring's point (about 0.2 cm3), box x[-9.5,30.5] y[-30.0,0.0] z[-13.4,13.4]"
    if ($rep -notmatch 'y\[-30\.0,') { throw "108-C has the wrong length: $rep" }
    $log += [SwBuild]::Save($d)
    $log += [SwTools]::ExportViews($d, $np, "hip_support_108-C")
    [SwBuild]::Close($d)
    $log += [SwTools]::ExportStlFine($path, (Join-Path $stlDir "$file (print 4).STL"))
  }

  # =============================================================== knee bodies 109-C / 110-C
  foreach ($b in @(@{ n = "109"; num = "109-C"; file = "109-C knee support body left"; text = "109 C"; zs = 1 }, @{ n = "110"; num = "110-C"; file = "110-C knee support body right"; text = "110 C"; zs = -1 })) {
    if (-not (want $b.n)) { continue }
    $path = Join-Path $np "$($b.file).SLDPRT"; $zs = $b.zs; $zm = -$zs
    if (Test-Path $path) { Remove-Item $path -Force }
    $log += [SwBuild]::NewPartFile($path); $d = [SwTools]::OpenEditable($path)
    $log += [SwBuild]::PolyExtrudeM($d, (rect $footY[0] $footY[1] $footZ[0] $footZ[1] $zs), 0.0, -$footT / 1000, "Foot plate", $true)
    $log += [SwBuild]::PolyExtrudeM($d, (rect $upY[0] $upY[1] $kColZ[0] $kColZ[1] $zs), 0.0, -$upT / 1000, "Upright", $true)
    $archPoly = mm @($archY[0], ($zs * $kColZ[0]), $archY[1], ($zs * $kColZ[0]), $archY[1], ($zs * $kColZ[1]), ($archY[0] + $archCh), ($zs * $kColZ[1]), $archY[0], ($zs * ($kColZ[1] - $archCh)))
    $log += [SwBuild]::PolyExtrudeM($d, $archPoly, 0.0, -$archLen / 1000, "Arch with chamfered corner", $true)
    $log += [SwBuild]::PolyCutY($d, (rect (-$winY) $winY $tabZ[0] $winZ[0] $zs), -$tabPocket / 1000, 0.001, "Tab pocket rear")
    $log += [SwBuild]::PolyCutY($d, (rect (-$winY) $winY $winZ[1] $tabZ[1] $zs), -$tabPocket / 1000, 0.001, "Tab pocket front")
    $log += [HS]::PolyCutThroughY($d, (rect (-$winY) $winY $winZ[0] $winZ[1] $zs), "Servo case window")
    foreach ($z in $tabHoleZ) { $log += [HS]::HoleY($d, 0.0, $zm * $z / 1000, $tabHoleD / 1000, "Tab screw hole M2 z$z") }
    foreach ($a in $jointA) { $log += [HS]::HoleX($d, -$a / 1000, 0.0, $pilotD / 1000, 0.035, 1, "Pilot hole M2 a$a") }
    $vB = [HS]::Vol($d)
    $log += [SwBuild]::PolyExtrudeM($d, (rect (-$kExtY) $kExtY $kExtZ[0] $kExtZ[1] $zs), 0.0, -$footT / 1000, "Foot plate, carried down", $true)
    # pad below the knee axis: |w| <= 8, from the arc r 19.8 down to v -24
    $pad = New-Object System.Collections.Generic.List[double]
    $pad.Add(-$kExtY / 1000); $pad.Add($zs * $kExtZ[1] / 1000); $pad.Add($kExtY / 1000); $pad.Add($zs * $kExtZ[1] / 1000)
    for ($y = $kExtY; $y -ge -$kExtY - 1e-9; $y -= 0.5) { $pad.Add($y / 1000); $pad.Add($zs * [Math]::Sqrt($padR * $padR - $y * $y) / 1000) }
    $log += [SwBuild]::PolyExtrudeM($d, $pad.ToArray(), 0.0, -$padEnd / 1000, "Inner bearing pad", $true)
    $vPad = [HS]::Vol($d) - $vB
    $log += "$($b.num): extension + pad added $('{0:F0}' -f $vPad) mm3 beyond rev B (extension alone 16 x 10 x 5 = 800)"
    if ($vPad -lt 1000 -or $vPad -gt 1500) { throw "pad volume is wrong on $($b.num)" }
    $zc = ($kColZ[0] + $kColZ[1]) / 2
    $log += engrave $d ([double[]]@(0.0145, (-$upT / 1000), ($zm * $zc / 1000))) ([double[]]@(0, 0, 1)) $b.text 4.0 "Part number $($b.num)"
    failed $b.num
    $log += [SwBuild]::SetAbs($d)
    $log += "$($b.num): " + [SwBuild]::Report($d) + " | expected box x[-8.0,27.5] y[-16.0,0.0] z " + $(if ($zm -gt 0) { "[-24.5,24.0]" } else { "[-24.0,24.5]" })
    $log += [SwBuild]::Save($d)
    $log += [SwTools]::ExportViews($d, $np, "knee_support_$($b.num)")
    [SwBuild]::Close($d)
    $log += [SwTools]::ExportStlFine($path, (Join-Path $stlDir "$($b.file) (print 1).STL"))
  }
} catch { $log += "ERROR: $_ $($_.ScriptStackTrace)" }
finally { if ($own) { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() } }
$log | Out-File (Join-Path $PSScriptRoot "build_revK_parts_log.txt") -Encoding utf8
$log
