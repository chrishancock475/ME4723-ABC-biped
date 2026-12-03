# build_nested_feet.ps1 - shins with NESTED FLAT FEET (2026-12-02; user: "yes, work up the nested feet with a flat
# mid-section", "Yes, build the CAD"). Why: on one leg the robot's only sideways support was the inward foot tab, both tabs
# shared one strip of floor, and the lift had to start with the weight on the tab's rear edge (docs/claude_notes, 2026-12-01).
# Here each foot reaches 13 mm past the body midline on its own and the two never share floor:
#   112-A = LEFT shin with the FRAME foot: a rail under the leg 116 mm long and two bars (toe and heel) across the midline.
#   113-A = RIGHT shin with the PAD foot: a strip under the leg 80 mm long and a tongue 42 mm long that sits between the bars.
# A bar that supports sideways has to be on the floor, so the sole is FLAT (z = 0) with chamfered ends: the foot does not
# roll. The walk that goes with it is flat-footed (standing shin vertical), 20 mm per step; it needs its own gait planner.
# Both are copies of 105-J (never opened for writing) with the tab cut off and flat plates added. Frame as 105-J: Y 0 = boss
# face, inward (toward the midline) = -Y, the midline at y = -40.95, sole at z = 0, hub at x 0 z 100; the shapes are the same
# toward +x and -x, so it does not matter that the right shin sits turned half a turn.
# Sizes [mm]: plates 6 thick; rail and strip on the old foot's footprint y -10..17; bars and tongue from there to y -53.95;
# frame opening x -46..46 (92), tongue x -21..21: 5 mm to a bar at a full 20 mm step; tongue tip to the other foot's rail 18.
# Works in an open SolidWorks or starts a hidden one. Log: build_nested_feet_log.txt.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$hs = [regex]::Match((Get-Content "$PSScriptRoot\build_hip_support.ps1" -Raw), '(?s)\$hs = @"\r?\n(.*?)\r?\n"@').Groups[1].Value
if (-not $hs) { throw "class HS not found in build_hip_support.ps1" }
$rkSrc = Get-Content "$PSScriptRoot\build_revK_parts.ps1" -Raw
$parts = foreach ($n in 'att', 'rk', 'tk') {
  $m = [regex]::Match($rkSrc, '(?s)\$' + $n + ' = @"\r?\n(.*?)\r?\n"@'); if (-not $m.Success) { throw "class block `$$n not found in build_revK_parts.ps1" }
  $m.Groups[1].Value
}
$nf = @"
public static class NF {
  // closed polygon (Top Plane sketch coordinates) cut between part Y = yLo and yHi, both on the same side of the Top Plane.
  // SwBuild.PolyCutYOffset judges a cut by its faces reaching yLo; this cut removes a whole limb, so it is judged by the
  // volume it removes (vMin..vMax mm3) and by the part's box no longer reaching yLo (the limb is gone).
  public static string CutLimbY(ModelDoc2 doc, double[] xy, double yLo, double yHi, double vMin, double vMax, string name) {
    double v0 = HS.Vol(doc); string tried = ""; double s0 = Math.Abs(yHi) < Math.Abs(yLo) ? yHi : yLo;
    for (int c = 0; c < 4; c++) {
      bool dir = (c & 1) == 1, flipStart = (c & 2) == 2;
      doc.ClearSelection2(true);
      if (!doc.Extension.SelectByID2("Top Plane", "PLANE", 0, 0, 0, false, 0, null, 0)) return name + ": no Top Plane";
      doc.SketchManager.InsertSketch(true); doc.SketchManager.AddToDB = true;
      int n = xy.Length / 2;
      for (int i = 0; i < n; i++) { int j = (i + 1) % n; doc.SketchManager.CreateLine(xy[2 * i], xy[2 * i + 1], 0, xy[2 * j], xy[2 * j + 1], 0); }
      doc.SketchManager.AddToDB = false;
      Feature f = (Feature)doc.FeatureManager.FeatureCut4(true, false, dir, (int)swEndConditions_e.swEndCondBlind, 0, yHi - yLo, 0,
        false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false,
        (int)swStartConditions_e.swStartOffset, Math.Abs(s0), flipStart, false);
      if (f == null) {
        if (doc.SketchManager.ActiveSketch != null) doc.SketchManager.InsertSketch(true);
        Feature sk = (Feature)doc.FeatureByPositionReverse(0);
        if (sk != null && sk.GetTypeName2() == "ProfileFeature") { doc.ClearSelection2(true); sk.Select2(false, 0); doc.Extension.DeleteSelection2(0); }
        doc.ClearSelection2(true); tried += " c" + c + ":none"; continue; }
      double dv = v0 - HS.Vol(doc);
      double[] bb = (double[])((PartDoc)doc).GetPartBox(true);
      double ymin = Math.Min(bb[1], bb[4]) * 1000;
      if (dv >= vMin && dv <= vMax && ymin > yLo * 1000 + 40) { f.Name = name; return string.Format("{0}: ok, removed {1:F0} mm3, the part now starts at y {2:F2} (the knee boss; the tab reached -61.1)", name, dv, ymin); }
      tried += string.Format(" c{0}:removed {1:F0} ymin {2:F2}", c, dv, ymin);
      f.Select2(false, 0); doc.Extension.DeleteSelection2((int)swDeleteSelectionOptions_e.swDelete_Absorbed);
    }
    return name + ": FAILED (" + tried + ")";
  }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '') + "`n" + $hs + "`n" + ($parts -join "`n") + "`n" + $nf) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$stlDir = Join-Path $root "STL for printing"
# polygon given as (x, z) pairs in part mm -> Top Plane sketch points (x, -z) in metres
function prof([double[]]$xz) { $o = New-Object System.Collections.Generic.List[double]; for ($i = 0; $i -lt $xz.Length; $i += 2) { $o.Add($xz[$i] / 1000); $o.Add(-$xz[$i + 1] / 1000) }; ,$o.ToArray() }
function engrave($d, [double[]]$face, [double[]]$dir, [string]$text, [double]$h, [string]$name) {
  $r = [SwBuild]::EngraveText($d, $face, $dir, $text, $h / 1000.0, 0.0006, $name)
  $m = [regex]::Match($r, 'sketch x axis = model \(([-\d.]+), ([-\d.]+), ([-\d.]+)\)')
  if ($m.Success) { $ax = [double[]]@([double]$m.Groups[1].Value, [double]$m.Groups[2].Value, [double]$m.Groups[3].Value)
    $r = $r + " | retry: " + [SwBuild]::EngraveText($d, $face, $ax, $text, $h / 1000.0, 0.0006, $name) }
  $r
}
$log = @("build_nested_feet $(Get-Date -Format s)")
function failed([string]$what) { if ($script:log | Where-Object { $_ -match 'FAILED|no Top Plane|zero height|:null' }) { throw "a feature failed on $what" } }

# ---------------- dimensions (mm)
$T = 6.0                      # plate thickness
$yIn = -10.0; $yOut = 15.0    # across the leg: from the old foot's inner edge to the face that carries the part number (y 15)
$yTip = -53.95                # inner end of the bars and of the tongue: 13 mm past the midline (y -40.95)
$railX = 58.0                 # frame: half length of the rail (116 long)
$barIn = 46.0                 # frame: inner face of the bars (opening 92)
$tongX = 21.0                 # pad: half length of the tongue (42)
$stripX = 40.0                # pad: half length of the strip under the leg (80)
$ch = 3.0; $lead = 2.5        # end chamfers on the floor side (roll-off), lead-in chamfers where pad and bars meet

$own = -not [Att]::Attach(); $log += $(if ($own) { "started a hidden SolidWorks" } else { "working in the SolidWorks that is open (nothing hidden or closed)" })
try {
  $src = Join-Path $np "105-J shin and foot continuous bar.SLDPRT"
  $jobs = @(
    @{ text = "112 A"; file = "112-A shin left frame foot"; kind = "frame" },
    @{ text = "113 A"; file = "113-A shin right pad foot"; kind = "pad" })
  foreach ($K in $jobs) {
    $log = @($log | Where-Object { $_ -notmatch 'FAILED|no Top Plane|zero height|:null' } )   # each part judged on its own lines
    $path = Join-Path $np "$($K.file).SLDPRT"; if (Test-Path $path) { Remove-Item $path -Force }     # this script's own output
    Copy-Item $src $path -Force
    $d = [SwTools]::OpenEditable($path)
    $log += "$($K.text) from 105-J: " + [SwBuild]::Report($d); $v0 = [HS]::Vol($d)
    # 1. the old tab off: everything inward of the foot's inner edge, from below the sole to above the tab and its fillets
    $log += [NF]::CutLimbY($d, (prof @(-60, -1, 60, -1, 60, 14, -60, 14)), -0.0625, $yIn / 1000, 5000, 12000, "Old tab off")
    $v1 = [HS]::Vol($d); $log += "  after the tab cut: volume change $('{0:F0}' -f ($v1 - $v0)) mm3 (the tab was 42 x 51 x 4 = about 8600 mm3 with its fillets)"
    if ($K.kind -eq "frame") {
      # 2. rail: flat plate under the leg, chamfered toe and heel
      $log += [RK]::PolyBossY($d, (prof @((-$railX + $ch), 0, ($railX - $ch), 0, $railX, $ch, $railX, $T, (-$railX), $T, (-$railX), $ch)), $yIn / 1000, $yOut / 1000, "Frame rail")
      # 3. the two bars: toe and heel, from the rail (1 mm into it) across the midline; lead-in chamfer on the inner top edge
      $log += [RK]::PolyBossY($d, (prof @($barIn, 0, ($railX - $ch), 0, $railX, $ch, $railX, $T, ($barIn + $lead), $T, $barIn, ($T - $lead))), $yTip / 1000, ($yIn + 1) / 1000, "Frame toe bar")
      $log += [RK]::PolyBossY($d, (prof @((-$barIn), 0, (-$barIn), ($T - $lead), (-$barIn - $lead), $T, (-$railX), $T, (-$railX), $ch, (-$railX + $ch), 0)), $yTip / 1000, ($yIn + 1) / 1000, "Frame heel bar")
      $expect = "x[-58.0,58.0] y[-54.0,17.0]"
    } else {
      # 2. strip under the leg
      $log += [RK]::PolyBossY($d, (prof @((-$stripX + $ch), 0, ($stripX - $ch), 0, $stripX, $ch, $stripX, $T, (-$stripX), $T, (-$stripX), $ch)), $yIn / 1000, $yOut / 1000, "Pad strip")
      # 3. tongue: from the strip (1 mm into it) across the midline; lead-in chamfers on the floor-side ends
      $log += [RK]::PolyBossY($d, (prof @((-$tongX + $lead), 0, ($tongX - $lead), 0, $tongX, $lead, $tongX, $T, (-$tongX), $T, (-$tongX), $lead)), $yTip / 1000, ($yIn + 1) / 1000, "Pad tongue")
      $expect = "x[-46.8,46.8] y[-54.0,17.0]"
    }
    $log += [SwBuild]::DeleteFeature($d, "Part number 105-J")
    $log += engrave $d ([double[]]@(0.0, 0.015, 0.0075)) ([double[]]@(1, 0, 0)) $K.text 5.0 "Part number $($K.text -replace ' ', '-')"
    failed $K.text
    $log += [SwBuild]::SetAbs($d)
    $log += "$($K.text): " + [SwBuild]::Report($d) + " | expected box $expect z[0.0,120.0] | volume change against 105-J $('{0:F0}' -f ([HS]::Vol($d) - $v0)) mm3"
    $log += [SwBuild]::Save($d)
    $log += [SwTools]::ExportViews($d, $np, "label_$($K.text -replace ' ', '-')")
    [SwBuild]::Close($d)
    $log += [SwTools]::ExportStlFine($path, (Join-Path $stlDir "$($K.file) (print 1).STL"))
  }
} catch { $log += "ERROR: $_ $($_.ScriptStackTrace)" }
finally { if ($own) { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() } }
$log | Out-File (Join-Path $PSScriptRoot "build_nested_feet_log.txt") -Encoding utf8
$log
