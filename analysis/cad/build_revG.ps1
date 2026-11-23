# build_revG.ps1 - assembly revision G: rev F with the Arduino stack (Motor Carrier + Nano 33 IoT, XT30) DROP mm LOWER,
# so a micro-USB plug can reach the Nano under the R hip servo with the motors installed, plus a USB access hole in the
# -X side wall. Side walls, servo windows, hips and legs stay where they are.
#   -DROP  [mm] Arduino stack / floor drop vs rev F. Default 7 (2026-11-20): just enough for a micro-USB overmold
#          (envelope 12 x 9 mm on the port axis; rev F axis Y 22.35) to pass 2.15 mm under the R hip servo, whose
#          underside is flat at chassis Y 22.0 over X -46..-26. (First version: 15.)
#   -BATT  [mm] battery centre below the hip (default 70 as rev F). The holder and its screws move with it.
#  1. "arduino chassis revG usb.SLDPRT" = copy of "arduino chassis revC light" with the floor DROP mm lower:
#     - old floor (Y -5..0) and standoffs removed inside the walls (|X| < 41, |Z| < 26);
#     - walls extended down to the new 5 mm floor (Y -DROP-5..-DROP);
#     - on the new floor, the same features as before: 4 standoffs (team 2 mm pad + raised part |X| 35.3..41 to 6 mm),
#       M2.5 holes, centre M3 hole, bracket M3 holes + flush nut pockets at X +-20, quadrant pockets 2.5 deep, XT30 opening;
#     - shin relief notches at the bottom corners only when DROP > 10 (the sim shins come within 12.4 mm of the rev F bottom);
#     - USB access hole (-X wall) on the Nano port axis.
#  2. "battery drop bracket v6 <BATT>mm.SLDPRT" = v5 layout with struts BATT - DROP - 49 mm (gussets when >= 10 mm).
#  3. "walker assy revG.SLDASM" = copy of rev F; chassis + bracket replaced; boards, XT30 plug, bracket and its floor
#     screws/nuts moved down DROP; holder + its screws/nuts moved by 70 - BATT.
# Chassis local (mm): X lateral, Y up (old floor top = 0 = Top Plane), Z fore-aft. New files only.
param([double]$DROP = 7.0, [double]$BATT = 70.0)
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
Add-Type -ReferencedAssemblies $refs -TypeDefinition @"
using System; using SolidWorks.Interop.sldworks;
public static class AsmG {
  static Component2 Find(ModelDoc2 doc, string name) {
    foreach (object o in (object[])((AssemblyDoc)doc).GetComponents(true)) { Component2 c = (Component2)o; if (c.Name2 == name) return c; }
    return null;
  }
  public static string[] Names(ModelDoc2 doc) {
    var l = new System.Collections.Generic.List<string>();
    foreach (object o in (object[])((AssemblyDoc)doc).GetComponents(true)) l.Add(((Component2)o).Name2);
    l.Sort(); return l.ToArray();
  }
  public static double[] Pos(ModelDoc2 doc, string name) {
    Component2 c = Find(doc, name); if (c == null) return null;
    double[] t = (double[])c.Transform2.ArrayData; return new double[] { t[9] * 1000, t[10] * 1000, t[11] * 1000 };
  }
  // full transform (rotation 9 values, then translation x y z in metres)
  public static double[] Tf(ModelDoc2 doc, string name) {
    Component2 c = Find(doc, name); if (c == null) return null;
    double[] t = (double[])c.Transform2.ArrayData; double[] r = new double[12]; Array.Copy(t, r, 12); return r;
  }
  // component bounding box in the assembly [mm]
  public static string Box(ModelDoc2 doc, string name) {
    Component2 c = Find(doc, name); if (c == null) return name + ": not found";
    double[] b = (double[])c.GetBox(false, false);
    return String.Format("{0}: X {1:F1}..{2:F1}  Y {3:F1}..{4:F1}  Z {5:F1}..{6:F1}", name, b[0]*1000, b[3]*1000, b[1]*1000, b[4]*1000, b[2]*1000, b[5]*1000);
  }
}
"@
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$chSrc = Join-Path $np "arduino chassis revC light.SLDPRT"
$ch = Join-Path $np "arduino chassis revG usb.SLDPRT"
$brName = "battery drop bracket v6 $($BATT)mm"
$br6 = Join-Path $np "$brName.SLDPRT"
$asmF = Join-Path $np "walker assy revF.SLDASM"
$asmG = Join-Path $np "walker assy revG.SLDASM"
function mm([double[]]$v) { ,($v | ForEach-Object { $_ / 1000.0 }) }
function rect([double]$x0, [double]$z0, [double]$x1, [double]$z1) { ,@($x0, (-$z0), $x1, (-$z0), $x1, (-$z1), $x0, (-$z1)) }   # Top Plane sketch coords (sketch y = -Z)
function hexpts([double]$cx, [double]$cz, [double]$af) {
  $r = $af / [Math]::Sqrt(3); $p = New-Object System.Collections.Generic.List[double]
  for ($i = 0; $i -lt 6; $i++) { $a = $i * [Math]::PI / 3; $p.Add(($cx + $r * [Math]::Cos($a)) / 1000); $p.Add(-($cz + $r * [Math]::Sin($a)) / 1000) }
  ,$p.ToArray()
}
function vol([string]$rep) { [double]([regex]::Match($rep, 'volume ([\d.]+)').Groups[1].Value) }
$FT = -$DROP; $FB = -$DROP - 5.0                        # new floor top / bottom (chassis Y, mm)
$STRUT = $BATT - $DROP - 49.0                          # rev F: 70 - 0 - 49 = 21
if ($STRUT -lt 3) { throw "battery $BATT mm with drop $DROP leaves a $STRUT mm strut - too short" }
$UAX = 22.35 - $DROP                                   # Nano micro-USB axis height (chassis Y)
$log = @("rev G: Arduino stack and floor $DROP mm lower (new floor Y $FB..$FT mm); battery $BATT mm below the hip; bracket struts $STRUT mm; USB axis Y $UAX")
[SwTools]::Connect($false) | Out-Null
try {
  $scratch = Join-Path $env:TEMP "revG_conv_scratch.SLDPRT"
  $log += [SwBuild]::NewPartFile($scratch); $ds = [SwTools]::OpenEditable($scratch)
  $log += "convention: " + [SwBuild]::PolyExtrudeM($ds, (mm @(0, 0, 5, 0, 5, 5, 0, 5)), $FT / 1000, ($FT + 2) / 1000, "probe", $false)
  [SwTools]::CloseAll()
  # ---------------- 1. chassis rev G
  Copy-Item $chSrc $ch -Force
  $d = [SwTools]::OpenEditable($ch)
  $log += "chassis before: " + [SwBuild]::Report($d)
  # full footprint block from Y 0 down to the new floor bottom (merges with the old floor and the wall bottoms)
  $log += [SwBuild]::RectsTop($d, (mm @(-46, -31, 46, 31)), (-$FB) / 1000, $true, "Walls and floor extended down")
  # hollow it out inside the walls down to the new floor top; this also removes the old floor and its standoffs
  $log += [SwBuild]::PolyCutY($d, (mm (rect -41 -26 41 26)), $FT / 1000, 0.0061, "Old floor removed")
  $log += "after new floor: " + [SwBuild]::Report($d)
  # standoffs: team pad (|X| 33.6..41, 2 mm) + raised part (|X| 35.3..41, to 6 mm) on the new floor. PolyExtrudeM only
  # merges once it knows the start-offset convention for this Y sign pattern (learned on a scratch part above).
  foreach ($sx in 1, -1) { foreach ($sz in 1, -1) {
    $log += [SwBuild]::PolyExtrudeM($d, (mm (rect ($sx * 33.6) ($sz * 18.6) ($sx * 41) ($sz * 26))), $FT / 1000, ($FT + 2) / 1000, "Standoff pad $sx $sz", $true)
    $log += [SwBuild]::PolyExtrudeM($d, (mm (rect ($sx * 35.3) ($sz * 18.6) ($sx * 41) ($sz * 26))), $FT / 1000, ($FT + 6) / 1000, "Standoff raised $sx $sz", $true)
  } }
  $log += "after standoffs: " + [SwBuild]::Report($d)
  $log += [SwBuild]::HolesThrough($d, (mm @(37.3, 22.3, 2.5,  -37.3, 22.3, 2.5,  37.3, -22.3, 2.5,  -37.3, -22.3, 2.5)), "Standoff holes M2.5")
  $log += [SwBuild]::HolesThrough($d, (mm @(0, 0, 3.4)), "Centre hole M3")
  $log += [SwBuild]::HolesThrough($d, (mm @(20, 0, 3.4,  -20, 0, 3.4)), "Bracket screw holes M3")
  foreach ($sx in 1, -1) { $log += [SwBuild]::PolyCutY($d, (hexpts ($sx * 20) 0 5.7), ($FT - 2.5) / 1000, 0.001, "M3 nut pocket $sx") }
  foreach ($sx in 1, -1) { foreach ($sz in 1, -1) {
    $L = @(7, 7,  38, 7,  38, 17.6,  32.6, 17.6,  32.6, 23,  7, 23)
    $p = @(); for ($i = 0; $i -lt $L.Count; $i += 2) { $p += $sx * $L[$i]; $p += -($sz * $L[$i + 1]) }
    $log += [SwBuild]::PolyCutY($d, (mm $p), ($FT - 2.5) / 1000, 0.001, "Floor pocket $sx $sz")
  } }
  $log += [SwBuild]::PolyCutBoth($d, (mm @(-40.6, -18.3, -33.45, -18.3, -33.45, -6.02, -40.6, -6.02)), 0.05, 0.05, "XT30 floor opening")
  if ($DROP -gt 10) {
    # shin relief (needed at DROP 15): the swing shin passes along the front/back faces under the side walls (|X| 41..46),
    # sloping in under the bottom. Stepped notch at the 4 bottom corners, |X| 40..46: 6 mm tall for the first 4 mm in from
    # the face, 3 mm tall from 4 to 8 mm in.
    $vN0 = [SwBuild]::Report($d)
    foreach ($sx in 1, -1) { foreach ($sz in 1, -1) {
      $x0 = [Math]::Min($sx * 40, $sx * 46); $x1 = [Math]::Max($sx * 40, $sx * 46)
      foreach ($st in @(@(27, 31, 6), @(23, 27, 3))) {
        $z0 = [Math]::Min($sz * $st[0], $sz * $st[1]); $z1 = [Math]::Max($sz * $st[0], $sz * $st[1])
        $log += [SwBuild]::PolyCutYOffset($d, (mm (rect $x0 $z0 $x1 $z1)), $FB / 1000, ($FB + $st[2]) / 1000, "Shin relief $sx $sz ($($st[2]) mm)")
      }
    } }
    $vN1 = [SwBuild]::Report($d); $dv = (vol $vN1) - (vol $vN0)
    $log += "shin relief: $('{0:F3}' -f $dv) cm3 (expected -0.86)"
    if ([Math]::Abs($dv + 0.864) -gt 0.03) { throw "shin relief removed $('{0:F2}' -f $dv) cm3, expected -0.86 - stopping before save" }
  } else { $log += "no shin relief (drop $DROP <= 10)" }
  # USB access hole in the -X side wall (R leg side), on the Nano micro-USB axis (port at chassis X -24..-19, Z -3.8..3.7,
  # axis Y 22.35 - DROP). 12.5 x 9.5 mm, r 2: passes a micro-USB overmold up to about 12 x 9 mm. Inside, the carrier stays
  # 13.4 mm below the axis within |Z| < 6 between the port and the wall; the hip servo underside is at Y 22.0.
  $UZ = 6.25; $UY0 = $UAX - 4.75; $UY1 = $UAX + 4.75; $UR = 2.0
  if ($UY1 -gt 21.0) { throw "USB hole top Y $UY1 leaves under 1 mm of wall below the servo window (Y 22)" }
  $pts = New-Object System.Collections.Generic.List[double]
  $cz = @(($UZ - $UR), (-$UZ + $UR), (-$UZ + $UR), ($UZ - $UR)); $cy = @(($UY1 - $UR), ($UY1 - $UR), ($UY0 + $UR), ($UY0 + $UR))
  for ($k = 0; $k -lt 4; $k++) { for ($i = 0; $i -le 6; $i++) { $ang = (90 * $k + 15 * $i) * [Math]::PI / 180
    $pts.Add(($cz[$k] + $UR * [Math]::Cos($ang)) / 1000); $pts.Add(($cy[$k] + $UR * [Math]::Sin($ang)) / 1000) } }
  $vU0 = [SwBuild]::Report($d)
  $log += [SwBuild]::PolyCutRightBlind($d, $pts.ToArray(), 0.050, -1, "USB access hole")
  $dvU = (vol ([SwBuild]::Report($d))) - (vol $vU0); $expU = -((2 * $UZ) * ($UY1 - $UY0) - (4 - [Math]::PI) * $UR * $UR) * 5 / 1000
  $log += "USB hole Y $('{0:F2}' -f $UY0)..$('{0:F2}' -f $UY1), Z +-${UZ}: volume $('{0:F3}' -f $dvU) cm3 (expected $('{0:F3}' -f $expU))"
  if ([Math]::Abs($dvU - $expU) -gt 0.05) { throw "USB hole removed $('{0:F3}' -f $dvU) cm3 - stopping before save" }
  $log += [SwBuild]::SetAbs($d)
  $log += "CHASSIS revG: " + [SwBuild]::ComOf($d) + " | " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "chassis_revG")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "chassis_revG.stl"))
  [SwTools]::CloseAll()

  # ---------------- 2. bracket v6: v5 layout, STRUT mm struts. Frame: Y 0 = long plate top (against the floor)
  $tTop = 3.0; $tBot = 3.0; $Z1 = 8.0; $Z2 = 10.0; $yA = -($tTop + $STRUT); $yB = $yA - $tBot
  $log += [SwBuild]::NewPartFile($br6); $d = [SwTools]::OpenEditable($br6)
  $log += [SwBuild]::PolyExtrudeM($d, (mm @(-10, -22.5, 10, -22.5, 10, 22.5, -10, 22.5)), $yA / 1000, $yB / 1000, "Small plate (battery)", $true)
  $log += [SwBuild]::RectsTop($d, (mm @(-32, -12, 32, 12)), $tTop / 1000, $true, "Long plate (chassis)")
  $log += [SwBuild]::RectsTop($d, (mm @(-10, $Z1, 10, $Z2,  -10, (-$Z2), 10, (-$Z1))), ($tTop + $STRUT) / 1000, $true, "Struts")
  if ($STRUT -ge 10) {
    $tri = New-Object 'System.Collections.Generic.List[double[]]'
    foreach ($s in 1, -1) {
      $tri.Add([double[]](mm @(($s * $Z1), -3,  ($s * ($Z1 - 4)), -3,  ($s * $Z1), -7)))            # top inner 4 mm
      $tri.Add([double[]](mm @(($s * $Z2), -3,  ($s * ($Z2 + 2)), -3,  ($s * $Z2), -5)))            # top outer 2 mm
      $tri.Add([double[]](mm @(($s * $Z1), $yA, ($s * ($Z1 - 4)), $yA, ($s * $Z1), ($yA + 4))))     # bottom inner 4 mm
      $tri.Add([double[]](mm @(($s * $Z2), $yA, ($s * ($Z2 + 4)), $yA, ($s * $Z2), ($yA + 4))))     # bottom outer 4 mm
    }
    $vBefore = [SwBuild]::Report($d)
    $log += [SwBuild]::PolysRightMid($d, $tri, 0.020, -0.0145, 0.0145, "Gussets")
    $vAfter = [SwBuild]::Report($d)
    $boxSame = ([regex]::Match($vBefore, 'box .*').Value) -eq ([regex]::Match($vAfter, 'box .*').Value)
    $log += "gusset check: volume +$('{0:F2}' -f ((vol $vAfter) - (vol $vBefore))) cm3 (expected +1.04), bounding box unchanged: $boxSame"
    if ([Math]::Abs(((vol $vAfter) - (vol $vBefore)) - 1.04) -gt 0.08 -or -not $boxSame) { throw "gussets not where intended - stopping" }
  } else { $log += "no gussets (strut $STRUT mm < 10)" }
  $log += [SwBuild]::HolesThrough($d, (mm @(20, 0, 3.4,  -20, 0, 3.4)), "Chassis M3 holes")
  $log += [SwBuild]::HolesThrough($d, (mm @(0, 18, 3.4,  0, -18, 3.4)), "Battery M3 holes")
  $log += [SwBuild]::SetAbs($d)
  $log += "BRACKET v6: " + [SwBuild]::ComOf($d) + " | " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "drop_bracket_v6")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "drop_bracket_v6.stl"))
  [SwTools]::CloseAll()

  # ---------------- 3. assembly rev G
  Copy-Item $asmF $asmG -Force
  $a = [SwTools]::OpenEditable($asmG)
  $names = [AsmG]::Names($a)
  $log += "components: " + ($names -join ', ')
  $o = [AsmG]::Pos($a, "arduino chassis revC light-1"); $Y0 = $o[1]
  $log += [SwBuild]::Replace($a, "arduino chassis revC light-1", $ch)
  $log += [SwBuild]::Replace($a, "battery drop bracket v5 70mm-1", $br6)
  function Shift-Comp($a, [string]$c, [double]$dy) {
    $t = [AsmG]::Tf($a, $c); if ($null -eq $t) { return "shift: $c not found" }
    $r = [SwBuild]::Place($a, $c, [double[]]$t[0..8], $t[9], ($t[10] + $dy), $t[11])
    "$r : Y $('{0:F2}' -f ($t[10] * 1000)) -> $('{0:F2}' -f (($t[10] + $dy) * 1000)) mm"
  }
  $dy = -$DROP / 1000; $dyB = -($BATT - 70.0) / 1000
  foreach ($c in @("Arduino Nano Motor Carrier ABX00041 XT30 under-1", "Arduino Nano 33 IoT ABX00027-1", "XT30 male plug envelope-1", "$brName-1")) {
    $log += Shift-Comp $a $c $dy
  }
  # bracket-to-floor screws/nuts (Y above floor bottom - 10) move with the floor; the holder's own move with the battery
  foreach ($c in ($names | Where-Object { $_ -like "M3*" })) {
    $p = [AsmG]::Pos($a, $c)
    if ($p[1] -gt ($Y0 - 5.0 - 10.0)) { $log += Shift-Comp $a $c $dy } elseif ($dyB -ne 0) { $log += Shift-Comp $a $c $dyB } else { $log += "kept $c at Y $('{0:F2}' -f $p[1])" }
  }
  if ($dyB -ne 0) { $log += Shift-Comp $a "kit 18650 holder screw mount v3-1" $dyB }
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  foreach ($c in ([AsmG]::Names($a))) { $log += "  box " + [AsmG]::Box($a, $c) }
  $log += "chassis origin Y $('{0:F3}' -f $Y0) mm: new floor top $('{0:F2}' -f ($Y0 + $FT)), bottom $('{0:F2}' -f ($Y0 + $FB))"
  $log += [SwTools]::ExportViews($a, $np, "assembly_revG")
  $log += [SwBuild]::Save($a)
  [SwTools]::CloseAll()
  $log += [SwTools]::ExportStlFine($ch, (Join-Path $root "STL for printing\arduino chassis revG usb (print 1).stl"))
  $log += [SwTools]::ExportStlFine($br6, (Join-Path $root "STL for printing\$brName (print 1).stl"))
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "build_revG_log.txt")
