# pose_revJ_rest.ps1 - interference check of the REST POSE on the full-hardware assembly (2026-11-23).
# Copies "walker assy revJ.SLDASM" to "walker assy revJ rest pose.SLDASM" and turns each whole leg about the hip axis
# (assembly X axis through Y 910.57, Z 1303.13 mm): one leg +Deg, the other -Deg, knees straight (firmware REST_POSE_Q_DEG,
# legs straight down = the assembly's pose). Each leg = thigh, shin+foot, knee servo, both servo horns, horn screws and
# nuts, knee-servo tab screws and nuts. The hip servos, chassis, boards, battery mount and hip-tab screws stay put.
# Then runs SolidWorks interference detection and exports views. Rev J itself is not changed.
param([double]$Deg = 7.5)
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$hw = @"
public static class PoseJ {
  static Component2 Find(ModelDoc2 doc, string name) {
    foreach (object o in (object[])((AssemblyDoc)doc).GetComponents(true)) { Component2 c = (Component2)o; if (c.Name2 == name) return c; }
    return null;
  }
  public static string[] Names(ModelDoc2 doc) {
    var l = new List<string>(); foreach (object o in (object[])((AssemblyDoc)doc).GetComponents(true)) l.Add(((Component2)o).Name2); l.Sort(); return l.ToArray();
  }
  // suppress every mate (this copy only), so turning the legs is not undone by the mate solver
  public static string SuppressMates(ModelDoc2 doc) {
    ((AssemblyDoc)doc).ResolveAllLightWeightComponents(false);
    var sb = new System.Text.StringBuilder(); int n = 0;
    Feature f = (Feature)doc.FirstFeature();
    while (f != null) { if (f.GetTypeName2() == "MateGroup") n += Sub(f, sb); f = (Feature)f.GetNextFeature(); }
    return "mates suppressed in the copy: " + n + " (" + sb.ToString().TrimEnd(',', ' ') + ")";
  }
  static int Sub(Feature parent, System.Text.StringBuilder sb) {
    int n = 0; Feature m = (Feature)parent.GetFirstSubFeature();
    while (m != null) {
      string t = m.GetTypeName2();
      if (t == "FtrFolder" || t == "MateGroup") n += Sub(m, sb);
      else { bool ok = m.SetSuppression2(0, 2, null); if (ok) n++; sb.Append(m.Name + ":" + t + (ok ? "" : "(not suppressed)") + ", "); }
      m = (Feature)m.GetNextSubFeature();
    }
    return n;
  }
  public static double[] Pos(ModelDoc2 doc, string name) {
    double[] t = (double[])Find(doc, name).Transform2.ArrayData; return new double[] { t[9] * 1000, t[10] * 1000, t[11] * 1000, t[7], t[8] };
  }
  // centre of the component's box, assembly X [mm]
  public static double CenterX(ModelDoc2 doc, string name) {
    double[] b = (double[])Find(doc, name).GetBox(false, false); return (b[0] + b[3]) / 2 * 1000;
  }
  // the component's transform turned about the assembly X axis through (y0, z0) by a: rot (9) + translation [m], not applied
  public static double[] Turned(ModelDoc2 doc, string name, double y0, double z0, double a) {
    double[] t = (double[])Find(doc, name).Transform2.ArrayData; double cs = Math.Cos(a), sn = Math.Sin(a);
    double[,] Rr = { { 1, 0, 0 }, { 0, cs, sn }, { 0, -sn, cs } }; double[] n = new double[12];
    for (int i = 0; i < 3; i++) for (int j = 0; j < 3; j++) { double v = 0; for (int k = 0; k < 3; k++) v += t[3 * i + k] * Rr[k, j]; n[3 * i + j] = v; }
    double[] p = { t[9], t[10] - y0, t[11] - z0 };
    for (int j = 0; j < 3; j++) { double v = 0; for (int k = 0; k < 3; k++) v += p[k] * Rr[k, j]; n[9 + j] = v; }
    n[10] += y0; n[11] += z0; return n;
  }
  public static string PathOf(ModelDoc2 doc, string name) { return Find(doc, name).GetPathName(); }
  // rotate the component about the assembly X axis through (y0, z0) [m] by a [rad] (row-vector transforms: p' = (p - P) Rrow + P)
  public static string RotX(ModelDoc2 doc, string name, double y0, double z0, double a) {
    Component2 c = Find(doc, name); if (c == null) return name + ": not found";
    double[] t = (double[])c.Transform2.ArrayData; double cs = Math.Cos(a), sn = Math.Sin(a);
    // column rotation Rx = [1 0 0; 0 c -s; 0 s c]; row form Rrow = Rx^T = [1 0 0; 0 c s; 0 -s c]
    double[,] Rr = { { 1, 0, 0 }, { 0, cs, sn }, { 0, -sn, cs } };
    double[] n = new double[16];
    for (int i = 0; i < 3; i++) for (int j = 0; j < 3; j++) { double v = 0; for (int k = 0; k < 3; k++) v += t[3 * i + k] * Rr[k, j]; n[3 * i + j] = v; }
    double[] p = { t[9], t[10] - y0, t[11] - z0 };
    for (int j = 0; j < 3; j++) { double v = 0; for (int k = 0; k < 3; k++) v += p[k] * Rr[k, j]; n[9 + j] = v; }
    n[10] += y0; n[11] += z0; n[12] = 1;
    MathUtility mu = (MathUtility)SwTools.App.GetMathUtility();
    c.Transform2 = (MathTransform)mu.CreateTransform(n);
    return string.Format("{0}: turned {1:F1} deg", name, a * 180 / Math.PI);
  }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '') + "`n" + $hw) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$src = Join-Path $np "walker assy revJ.SLDASM"; $dst = Join-Path $np "walker assy revJ rest pose.SLDASM"
$log = @("pose_revJ_rest $(Get-Date -Format s): legs +-$Deg deg about the hip axis")
$Y0 = 0.91057; $Z0 = 1.30313; $XC = 687.86
# parts that turn with a leg (name prefixes) and the hardware instances that belong to the legs (from build_revJ_hardware_log)
$legPrefixes = @("ServoMotor 2-3", "210-A servo horn", "209-A M2x4", "205-A M2x8")
$legExact = @(1..4 | ForEach-Object { "206-A M2x10 pan head screw-$_" }) + @(1..12 | ForEach-Object { "204-A M2 hex nut-$_" })
[SwTools]::Connect($false) | Out-Null
try {
  Copy-Item $src $dst -Force
  $a = [SwTools]::OpenEditable($dst)
  $names = [PoseJ]::Names($a)
  $log += [PoseJ]::SuppressMates($a)
  $th = @($names | Where-Object { $_ -like "104-C*" -or $_ -like "105-C*" })
  foreach ($n in $th) { $p = [PoseJ]::Pos($a, $n); $log += "before: $n at ($('{0:F2}' -f $p[0]), $('{0:F2}' -f $p[1]), $('{0:F2}' -f $p[2])), link axis (Y,Z) = ($('{0:F4}' -f $p[3]), $('{0:F4}' -f $p[4]))" }
  $moved = 0
  # the right thigh, shin and knee servo (2-5) are MIRRORED components (they follow the left ones whatever their transform):
  # add free copies of the same parts at the right leg's rest position and suppress the mirrored instances (this file only)
  foreach ($n in @($names | Where-Object { (($_ -like "104-C*" -or $_ -like "105-C*") -and [PoseJ]::CenterX($a, $_) -gt $XC) -or $_ -eq "ServoMotor 2-5" })) {
    $ang = -$Deg * [Math]::PI / 180
    $tf = [PoseJ]::Turned($a, $n, $Y0, $Z0, $ang); $path = [PoseJ]::PathOf($a, $n)
    $r = [SwBuild]::Add($a, $path, $tf[9] + 0.05, $tf[10], $tf[11])
    if ($r -notmatch '^added (.*)$') { throw "add failed: $r" }
    $new = $Matches[1]; $null = [SwBuild]::Place($a, $new, [double[]]$tf[0..8], $tf[9], $tf[10], $tf[11])
    $log += "$n is mirrored: replaced by $new turned $(-$Deg) deg; " + [SwBuild]::Suppress($a, $n)
    $th += $new
  }
  $names = [PoseJ]::Names($a)
  foreach ($n in $names) {
    if ($n -like "104-C*" -or $n -like "105-C*") { continue }   # the left ones are turned below by hand
    $isLeg = ($legExact -contains $n) -or ($legPrefixes | Where-Object { $n.StartsWith($_) })
    if (-not $isLeg) { continue }
    try { $x = [PoseJ]::CenterX($a, $n) } catch { $log += "box failed for $($n): $_"; continue }
    $ang = if ($x -lt $XC) { $Deg } else { -$Deg }
    $log += [PoseJ]::RotX($a, $n, $Y0, $Z0, $ang * [Math]::PI / 180) + " (centre X $('{0:F1}' -f $x))"; $moved++
  }
  foreach ($n in @($names | Where-Object { ($_ -like "104-C*" -or $_ -like "105-C*") })) {
    try { if ([PoseJ]::CenterX($a, $n) -lt $XC) { $log += [PoseJ]::RotX($a, $n, $Y0, $Z0, $Deg * [Math]::PI / 180); $moved++ } } catch {}
  }
  $log += "components turned: $moved (expected 2 x 16 + 3 left thigh/shin/knee servo... = 35; the right thigh, shin and knee servo are the 3 added copies)"
  $log += [SwBuild]::MateErrors($a)
  foreach ($n in $th) { $p = [PoseJ]::Pos($a, $n); $log += "after rebuild: $n at ($('{0:F2}' -f $p[0]), $('{0:F2}' -f $p[1]), $('{0:F2}' -f $p[2])), link axis (Y,Z) = ($('{0:F4}' -f $p[3]), $('{0:F4}' -f $p[4]))" }
  $log += [SwBuild]::Interference($a)
  $log += [SwTools]::ExportViews($a, $np, "assembly_revJ_rest")
  $log += [SwBuild]::Save($a)
} catch { $log += "ERROR: $_ | at $($_.InvocationInfo.ScriptLineNumber): $($_.InvocationInfo.Line.Trim())" } finally { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() }
$log | Out-File (Join-Path $PSScriptRoot "pose_revJ_rest_log.txt") -Encoding utf8
$log
