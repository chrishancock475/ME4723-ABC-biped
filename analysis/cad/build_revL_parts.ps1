# build_revL_parts.ps1 - rev L parts: every nut sits in a pocket in the part it bears on, no screw threads into plastic, and
# the leg links in carbon-fibre ABS (2026-12-04, user: "take the most recent assembly make a new revision and run a
# materials change on some of the parts, i want the main linkages 105 111 and 104 to be made from chopped fiber abs ...
# and keep all other printed parts abs. I want you to recess all of the nuts in the part like you did with how the battery
# mount connects to the chassis so the nuts drop in and it is easier to assemble. and replace all tapped holes including but
# not limited to 106 and 107 with a recessed nut. run interference checks on all of this. update any mass differences").
#
# Hex pockets: M2 nut (204, 4.0 across flats x 1.6) -> 4.2 AF x 1.8 deep; M2.5 (208, 5.0 x 2.0) -> 5.2 x 2.2; M3 (201,
# 5.5 x 2.4) -> 5.7 x 2.6 (the battery mount's floor pockets are 5.7 AF). Every pocket is checked by its volume.
#   101-K chassis   = 101-J + 4 pockets in the side walls' INNER faces for the hip-servo tab nuts (x 41 -> 42.8 from the
#                     midline, 3.2 mm of wall left) + 4 pockets under the floor for the Motor Carrier nuts (Y -12 -> -9.8,
#                     in the standoffs). ABS.
#   102-G bracket   = 102-F + 2 bosses (r 4.8, 2.6 tall) on the plate's top face, each with an M3 pocket, for the 18650
#                     holder's two nuts (the plate is only 3 mm: a pocket in it would leave 0.6 mm). ABS.
#   104-K thigh     = 104-J + a hex WELL (4.2 AF, through the 8 mm hub rim) in place of each round horn-screw access hole:
#                     the horn screws now go in from the horn side and their nuts drop into the wells onto the plate; + a
#                     pocket in the OUTER face at each knee-servo tab hole (the tab screws now go in from the knee body's
#                     side, 3.2 mm of plate left). ABS-CF.
#   105-M shin left = 105-L + the two horn-screw wells.   111-C shin right = 111-B + the same.   ABS-CF.
#   106-D / 107-D   = 106-C / 107-C: the two M2 pilot holes (108's screws threaded into them) opened to 2.4 and an M2
#                     pocket in the arch's top face under 108's tongue at each. ABS.
#   109-D / 110-D   = 109-C / 110-C: the same on the arch's front face. ABS.
# Unchanged: 103-C (its flat-head screws pass through), 108-C / 108-D (clearance holes only).
# Material: ABS = SolidWorks' library ABS (1.02 g/cm3); ABS-CF = materials\team_abc.sldmat "ABS-CF Inland" (1.10 g/cm3,
#   ASSUMED typical value: the seller lists none).
# -Only 101,102,104,105,111,106,107,109,110 builds just those. Works in an open SolidWorks or starts a hidden one.
param([string[]]$Only = @())
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$hs = [regex]::Match((Get-Content "$PSScriptRoot\build_hip_support.ps1" -Raw), '(?s)\$hs = @"\r?\n(.*?)\r?\n"@').Groups[1].Value
if (-not $hs) { throw "class HS not found in build_hip_support.ps1" }
$rl = @"
public static class RL {
  static SldWorks App { get { return SwTools.App; } }
  static readonly string[] Planes = { "Right Plane", "Top Plane", "Front Plane" };
  public static bool Attach() {
    try { SwTools.App = (SldWorks)Marshal.GetActiveObject("SldWorks.Application"); return true; }
    catch { SwTools.Connect(false); return false; }
  }
  static void DropSketch(ModelDoc2 doc) {
    if (doc.SketchManager.ActiveSketch != null) doc.SketchManager.InsertSketch(true);
    Feature sk = (Feature)doc.FeatureByPositionReverse(0);
    if (sk != null && sk.GetTypeName2() == "ProfileFeature") { doc.ClearSelection2(true); sk.Select2(false, 0); doc.Extension.DeleteSelection2(0); }
    doc.ClearSelection2(true);
  }
  // A closed polygon given in MODEL coordinates (metres, x y z per point; its coordinate along axis k is ignored), sketched
  // on the plane normal to axis k (0 Right, 1 Top, 2 Front) through the model transform of the sketch (no sign guessing),
  // then cut (cut = true) or added and merged between model coordinates lo and hi along axis k. Kept only if the new
  // feature's faces lie within lo..hi along k, centred on the polygon across k, and the volume changed the right way.
  public static string Prism(ModelDoc2 doc, double[] pts, int k, double lo, double hi, bool cut, string name, out double dv) {
    dv = 0; double v0 = HS.Vol(doc); string tried = "";
    MathUtility mu = (MathUtility)App.GetMathUtility();
    int n = pts.Length / 3; double[] cen = new double[3];
    for (int i = 0; i < n; i++) for (int j = 0; j < 3; j++) cen[j] += pts[3 * i + j] / n;
    double near = Math.Abs(lo) < Math.Abs(hi) ? Math.Abs(lo) : Math.Abs(hi), far = Math.Max(Math.Abs(lo), Math.Abs(hi));
    for (int c = 0; c < 8; c++) {
      bool dir = (c & 1) == 1, flip = (c & 2) == 2; double off = (c & 4) == 4 ? far : near;
      bool useOff = off > 1e-9; if (!useOff && flip) continue;
      doc.ClearSelection2(true);
      if (!doc.Extension.SelectByID2(Planes[k], "PLANE", 0, 0, 0, false, 0, null, 0)) return name + ": no " + Planes[k];
      doc.SketchManager.InsertSketch(true); doc.SketchManager.AddToDB = true;
      Sketch sk = doc.SketchManager.ActiveSketch; MathTransform m2s = sk.ModelToSketchTransform;
      double[] sx = new double[n], sy = new double[n];
      for (int i = 0; i < n; i++) {
        double[] p = { pts[3 * i], pts[3 * i + 1], pts[3 * i + 2] }; p[k] = 0;
        double[] q = (double[])((MathPoint)((MathPoint)mu.CreatePoint(p)).MultiplyTransform(m2s)).ArrayData; sx[i] = q[0]; sy[i] = q[1];
      }
      for (int i = 0; i < n; i++) { int j = (i + 1) % n; doc.SketchManager.CreateLine(sx[i], sy[i], 0, sx[j], sy[j], 0); }
      doc.SketchManager.AddToDB = false;
      int st = useOff ? (int)swStartConditions_e.swStartOffset : (int)swStartConditions_e.swStartSketchPlane;
      Feature f = cut
        ? (Feature)doc.FeatureManager.FeatureCut4(true, false, dir, (int)swEndConditions_e.swEndCondBlind, 0, hi - lo, 0,
            false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false, st, off, flip, false)
        : (Feature)doc.FeatureManager.FeatureExtrusion3(true, false, dir, (int)swEndConditions_e.swEndCondBlind, 0, hi - lo, 0,
            false, false, false, false, 0, 0, false, false, false, false, true, true, true, st, off, flip);
      if (f == null) { DropSketch(doc); tried += " c" + c + ":null"; continue; }
      double[] mn = { 1e9, 1e9, 1e9 }, mx = { -1e9, -1e9, -1e9 }; object[] ff = (object[])f.GetFaces();
      if (ff != null) foreach (object o in ff) { double[] b = (double[])((Face2)o).GetBox();
        for (int j = 0; j < 3; j++) { mn[j] = Math.Min(mn[j], Math.Min(b[j], b[j + 3])); mx[j] = Math.Max(mx[j], Math.Max(b[j], b[j + 3])); } }
      double d = HS.Vol(doc) - v0; bool okC = true;
      for (int j = 0; j < 3; j++) if (j != k && Math.Abs((mn[j] + mx[j]) / 2 - cen[j]) > 3e-4) okC = false;
      bool ok = ff != null && ff.Length > 0 && mn[k] > lo - 3e-4 && mx[k] < hi + 3e-4 && mx[k] - mn[k] > 0.3 * (hi - lo) && (okC || !cut) && (cut ? d < -1e-3 : d > 1e-3);   // an added boss merges and shares faces: its volume is the check
      if (ok) { f.Name = name; dv = d; return string.Format("{0}: ok, {1} {2:F1} mm3 (faces along {3}: {4:F2}..{5:F2} mm)", name, cut ? "removed" : "added", Math.Abs(d), "XYZ"[k], mn[k] * 1000, mx[k] * 1000); }
      tried += string.Format(" c{0}:{1:F2}..{2:F2} dv {3:F1} centred {4}", c, mn[k] * 1000, mx[k] * 1000, d, okC);
      f.Select2(false, 0); doc.Extension.DeleteSelection2((int)swDeleteSelectionOptions_e.swDelete_Absorbed);
    }
    return name + ": FAILED (" + tried + ")";
  }
  // the engraved part number: the label cut's sketch text oldT -> newT, the feature renamed
  public static string Relabel(ModelDoc2 doc, string oldT, string newT) {
    int changed = 0; string log = ""; Feature f = (Feature)doc.FirstFeature();
    while (f != null) {
      Feature sf = (Feature)f.GetFirstSubFeature();
      while (sf != null) {
        if (sf.GetTypeName2() == "ProfileFeature") {
          object[] ts = (object[])((Sketch)sf.GetSpecificFeature2()).GetSketchTextSegments();
          bool has = false; if (ts != null) foreach (object o in ts) if (((SketchText)o).Text == oldT) has = true;
          if (has) {
            doc.ClearSelection2(true); sf.Select2(false, 0); doc.EditSketch();
            foreach (object ao in (object[])((Sketch)doc.SketchManager.ActiveSketch).GetSketchTextSegments()) { SketchText a = (SketchText)ao; if (a.Text == oldT) { a.Text = newT; changed++; } }
            doc.SketchManager.InsertSketch(true);
            f.Name = "Part number " + newT.Replace(' ', '-'); log += "label '" + oldT + "' -> '" + newT + "' (feature '" + f.Name + "')";
          }
        }
        sf = (Feature)sf.GetNextSubFeature();
      }
      f = (Feature)f.GetNextFeature();
    }
    if (changed == 0) return "relabel: NO sketch text '" + oldT + "': FAILED";
    doc.ForceRebuild3(false);
    int bad = 0; Feature g = (Feature)doc.FirstFeature(); while (g != null) { if (g.GetErrorCode() != 0) bad++; g = (Feature)g.GetNextFeature(); }
    return log + ", " + bad + " feature errors" + (bad > 0 ? " FAILED" : "");
  }
  public static string Material(ModelDoc2 doc, string db, string name) {
    ((PartDoc)doc).SetMaterialPropertyName2("", db, name);
    string got; string m = ((PartDoc)doc).GetMaterialPropertyName2("", out got);
    doc.ForceRebuild3(false);
    MassProperty mp = (MassProperty)doc.Extension.CreateMassProperty();
    return "material: " + m + " (" + got + "), density " + (mp == null ? 0 : mp.Density) + " kg/m3, mass " + (mp == null ? 0 : mp.Mass * 1000).ToString("F2") + " g" + (m == name ? "" : " FAILED");
  }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '') + "`n" + $hs + "`n" + $rl) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$stlDir = Join-Path $root "STL for printing"
# SolidWorks reads custom materials only from its material-database folders: the file is copied (when missing or changed)
# to its default "Custom Materials" folder as "Team ABC.sldmat" and named by that database name.
$matSrc = Join-Path $PSScriptRoot "materials\team_abc.sldmat"; $matDb = "Team ABC"; $cfName = "ABS-CF Inland"
$matDst = "C:\ProgramData\SOLIDWORKS\SOLIDWORKS 2026\Custom Materials\Team ABC.sldmat"
if (-not (Test-Path $matDst) -or ((Get-FileHash $matDst).Hash -ne (Get-FileHash $matSrc).Hash)) { Copy-Item $matSrc $matDst -Force }
$log = @("build_revL_parts $(Get-Date -Format s)  only: $($Only -join ',')")
function want([string]$n) { $Only.Count -eq 0 -or ($Only -contains $n) }

# ---------------- polygons in model coordinates (mm in, metres out)
$AF2 = 4.2; $D2 = 1.8; $AF25 = 5.2; $D25 = 2.2; $AF3 = 5.7; $D3 = 2.6
function V3([double]$a, [double]$b, [double]$c) { ,[double[]]@($a, $b, $c) }
# hexagon of across-flats af centred on c, in the plane spanned by e1 / e2 (unit vectors), a CORNER along e1
function hexM([double[]]$c, [double]$af, [double[]]$e1, [double[]]$e2) {
  $r = $af / [Math]::Sqrt(3); $p = New-Object System.Collections.Generic.List[double]
  for ($i = 0; $i -lt 6; $i++) { $t = $i * [Math]::PI / 3
    for ($j = 0; $j -lt 3; $j++) { $p.Add(($c[$j] + $r * ([Math]::Cos($t) * $e1[$j] + [Math]::Sin($t) * $e2[$j])) / 1000) } }
  ,$p.ToArray()
}
function circM([double[]]$c, [double]$r, [double[]]$e1, [double[]]$e2, [int]$n = 48) {
  $rr = $r / [Math]::Cos([Math]::PI / $n)                       # circumscribed: the polygon's flats are at r
  $p = New-Object System.Collections.Generic.List[double]
  for ($i = 0; $i -lt $n; $i++) { $t = 2 * $i * [Math]::PI / $n
    for ($j = 0; $j -lt 3; $j++) { $p.Add(($c[$j] + $rr * ([Math]::Cos($t) * $e1[$j] + [Math]::Sin($t) * $e2[$j])) / 1000) } }
  ,$p.ToArray()
}
$eX = V3 1 0 0; $eY = V3 0 1 0; $eZ = V3 0 0 1      # (not $X / $Y / $Z: PowerShell names ignore case, and $y, $z are loop variables)
$hexA = { param($af) [Math]::Sqrt(3) / 2 * $af * $af }
function feat($d, [double[]]$poly, [int]$k, [double]$lo, [double]$hi, [bool]$cut, [string]$name, [double]$exp, [double]$tol) {
  $dv = 0.0; $r = [RL]::Prism($d, $poly, $k, $lo / 1000, $hi / 1000, $cut, $name, [ref]$dv)
  $a = [Math]::Abs($dv); $ok = $r -notmatch 'FAILED' -and [Math]::Abs($a - $exp) -le $tol * $exp
  $script:log += "$r | expected $('{0:F1}' -f $exp) mm3 $(if ($ok) { 'ok' } else { 'WRONG' })"
  if (-not $ok) { throw "$name on $script:cur : $r (expected $exp mm3)" }
}
function hexPocket($d, [double[]]$c, [double]$af, [int]$k, [double[]]$e1, [double[]]$e2, [double]$lo, [double]$hi, [double]$holeD, [string]$name) {
  $exp = ((& $hexA $af) - [Math]::PI * $holeD * $holeD / 4) * ($hi - $lo)
  feat $d (hexM $c $af $e1 $e2) $k $lo $hi $true $name $exp 0.08
}
function finish($d, [string]$path, [string]$stlName, [bool]$cf, [string]$num) {
  if ($cf) { $m = [RL]::Material($d, $matDb, $cfName) } else { $null = [SwBuild]::SetAbs($d); $m = [RL]::Material($d, "SOLIDWORKS Materials", "ABS") }
  $script:log += "${num}: $m"; if ($m -match 'FAILED') { throw "material not set on $num" }
  $script:log += "${num}: " + [SwBuild]::Report($d)
  $script:log += [SwBuild]::Save($d)
  $script:log += [SwTools]::ExportViews($d, $np, "revL_$num")
  [SwBuild]::Close($d)
  $script:log += [SwTools]::ExportStlFine($path, (Join-Path $stlDir "$stlName.STL"))
}
function Open-Rev([string]$src, [string]$dst, [string]$oldT, [string]$newT) {
  $path = Join-Path $np "$dst.SLDPRT"; if (Test-Path $path) { Remove-Item $path -Force }      # this script's own output
  Copy-Item (Join-Path $np "$src.SLDPRT") $path -Force
  $d = [SwTools]::OpenEditable($path); $script:cur = $newT
  $script:log += "$newT from ${src}: " + [SwBuild]::Report($d)
  $r = [RL]::Relabel($d, $oldT, $newT); $script:log += $r; if ($r -match 'FAILED') { throw "relabel failed on $newT" }
  @($d, $path)
}

$own = -not [RL]::Attach(); $log += $(if ($own) { "started a hidden SolidWorks" } else { "working in the SolidWorks that is open (nothing hidden or closed)" })
try {
  # =============================================================== 101-K chassis (part frame: x across, Y up, Z forward)
  if (want "101") {
    $d, $path = Open-Rev "101-J arduino chassis revJ hardware" "101-K arduino chassis nut pockets" "101 J" "101 K"
    foreach ($s in 1, -1) { foreach ($z in 9.0, -20.0) {
      $lo = [Math]::Min($s * 41.0, $s * 42.8); $hi = [Math]::Max($s * 41.0, $s * 42.8)
      hexPocket $d (V3 ($s * 41.9) 28.1 $z) $AF2 0 $eY $eZ $lo $hi 2.4 "Hip tab nut pocket $(if ($s -gt 0) {'+X'} else {'-X'}) z$z"
    } }
    foreach ($sx in 1, -1) { foreach ($sz in 1, -1) {
      hexPocket $d (V3 ($sx * 37.3) -10.9 ($sz * 22.3)) $AF25 1 $eX $eZ -12.0 (-12.0 + $D25) 2.9 "Carrier nut pocket $sx $sz"
    } }
    finish $d $path "101-K arduino chassis nut pockets (print 1)" $false "101-K"
  }
  # =============================================================== 102-G bracket (part frame: as the assembly, Y up)
  if (want "102") {
    $d, $path = Open-Rev "102-F battery drop bracket v6 70mm" "102-G battery drop bracket nut bosses" "102 F" "102 G"
    foreach ($z in 18.0, -18.0) {
      feat $d (circM (V3 0 -17 $z) 4.8 $eX $eZ) 1 -17.0 (-17.0 + $D3) $false "Nut boss z$z" ([Math]::PI * 4.8 * 4.8 * $D3) 0.04
      hexPocket $d (V3 0 -15.7 $z) $AF3 1 $eX $eZ -17.0 (-17.0 + $D3) 0.0 "Holder nut pocket z$z"
    }
    finish $d $path "102-G battery drop bracket nut bosses (print 1)" $false "102-G"
  }
  # =============================================================== links (frame: Y 0 = outer / boss face, Y 5 = horn side, hub z 100)
  $links = @(
    @{ n = "104"; src = "104-J thigh linkage unbroken bars"; dst = "104-K thigh linkage nut wells CF"; oldT = "104 J"; newT = "104 K"; knee = $true },
    @{ n = "105"; src = "105-L shin and foot left tab 4 mm to heel"; dst = "105-M shin left nut wells CF"; oldT = "105 L"; newT = "105 M"; knee = $false },
    @{ n = "111"; src = "111-B shin and foot right tab 4 mm to heel"; dst = "111-C shin right nut wells CF"; oldT = "111 B"; newT = "111 C"; knee = $false })
  foreach ($L in $links) {
    if (-not (want $L.n)) { continue }
    $d, $path = Open-Rev $L.src $L.dst $L.oldT $L.newT
    foreach ($z in 86.5, 113.5) {
      # the round access hole (r 3.3, Y 0..-8) filled, then a hex well through the rim down to the plate
      $fill = [Math]::PI * 3.35 * 3.35 * 8.0 - [Math]::PI * (3.35 * 3.35 - 3.3 * 3.3) * 8.0
      feat $d (circM (V3 0 -4 $z) 3.35 $eX $eZ) 1 -8.0 0.0 $false "Access hole filled z$z" $fill 0.06
      feat $d (hexM (V3 0 -4 $z) $AF2 $eX $eZ) 1 -8.0 0.0 $true "Horn nut well z$z" ((& $hexA $AF2) * 8.0) 0.04
    }
    if ($L.knee) { foreach ($z in -9.1, 19.9) { hexPocket $d (V3 0 0.9 $z) $AF2 1 $eX $eZ 0.0 $D2 2.4 "Knee tab nut pocket z$z" } }
    finish $d $path "$($L.dst) (print $(if ($L.knee) { 2 } else { 1 }))" $true $L.newT.Replace(' ', '-')     # two thighs, one shin of each hand
  }
  # =============================================================== support bodies: 108's screws get nuts (frame: X = up / forward, Y = -(out of the face))
  $bodies = @(
    @{ n = "106"; src = "106-C hip support body left"; dst = "106-D hip support body left nut pockets"; oldT = "106 C"; newT = "106 D"; hip = $true },
    @{ n = "107"; src = "107-C hip support body right"; dst = "107-D hip support body right nut pockets"; oldT = "107 C"; newT = "107 D"; hip = $true },
    @{ n = "109"; src = "109-C knee support body left"; dst = "109-D knee support body left nut pockets"; oldT = "109 C"; newT = "109 D"; hip = $false },
    @{ n = "110"; src = "110-C knee support body right"; dst = "110-D knee support body right nut pockets"; oldT = "110 C"; newT = "110 D"; hip = $false })
  foreach ($B in $bodies) {
    if (-not (want $B.n)) { continue }
    $d, $path = Open-Rev $B.src $B.dst $B.oldT $B.newT
    foreach ($y in -7.5, -13.0) {
      # pilot 1.8 -> clearance 2.4 over the screw's length (tip at X 22.5); on the hip bodies the pad stays solid below
      $exp = if ($B.hip) { [Math]::PI * 1.44 * 5.5 - [Math]::PI * 0.81 * 5.0 } else { [Math]::PI * (1.44 - 0.81) * 5.0 }
      feat $d (circM (V3 25 $y 0) 1.2 $eZ $eY 36) 0 22.0 27.5 $true "Clearance hole M2 Y$y" $exp 0.08
      # 2026-12-05 (user: "the nuts should be on the other side of the surface they are on recessed so that the force of
      # the screw pushes them into the plastic not out of it and it does not interfere with the motion of the joint"):
      # the nut pocket is cut UP into the arch from its UNDERSIDE (the side away from 108's tongue), so the screw pulls the
      # nut against the pocket's roof. Hip: the underside there is the bearing pad over the thigh (r 19.8 / 20.2 about the
      # hip axis); roof at X 22.4, so the nut (1.6) sits 0.6 / 1.0 mm above the bearing face, and 108's screws become
      # M2 x 10 (tip at 20.5: through the nut, 0.3 short of the bearing face). Knee: the underside is the arch's inner face
      # (X 22.5, 2.5 mm from the shin); roof at X 24.5, nut 0.4 mm inside the face, the M2 x 8's tip ends at the face.
      if ($B.hip) {
        $surf = if ($y -gt -10) { 19.8 } else { 20.2 }                      # pad 1 (x 51.5..56.4) / pad 2 (56.4..62) at Z 0
        $exp = (& $hexA $AF2) * (22.4 - ($surf - 0.08)) - [Math]::PI * 1.44 * 0.4   # (the pad's arc dips 0.15 at the hex's corners)
        feat $d (hexM (V3 21 $y 0) $AF2 $eZ $eY) 0 19.0 22.4 $true "Nut pocket M2 from below Y$y" $exp 0.10
      } else {
        $exp = (& $hexA $AF2) * 2.0 - [Math]::PI * 1.44 * 2.0
        feat $d (hexM (V3 23 $y 0) $AF2 $eZ $eY) 0 21.5 24.5 $true "Nut pocket M2 from below Y$y" $exp 0.15
      }
    }
    finish $d $path "$($B.dst) (print 1)" $false $B.newT.Replace(' ', '-')
  }
} catch { $log += "ERROR: $_ $($_.ScriptStackTrace)" }
finally { if ($own) { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() } }
$log | Out-File (Join-Path $PSScriptRoot "build_revL_parts_log.txt") -Encoding utf8
$log
