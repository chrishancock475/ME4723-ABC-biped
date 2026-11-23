# build_bracket_v3.ps1 - battery drop bracket turned the other way up: LONG plate on top against the chassis floor, SMALL
# plate at the bottom carrying the battery holder (all M3, 3.4 mm clearance holes). Battery centre stays 110 mm below the hip.
#  TOP (long plate 70 x 22 mm, running side to side, X): 2 x M3x8 socket head from BELOW at X +-20, Z 0 into M3 nuts sitting
#      FLUSH in hex pockets (5.7 AF, 2.5 deep) in the top of the chassis floor (on the full-thickness centre rib, |Z| < 7).
#      The heads are outside the struts and outside the battery holder (|X| <= 10.5): straight access from below.
#  BOTTOM (small plate 20 x 45 mm): 2 x M3x10 countersunk from inside the holder up through holder base + small plate at
#      Z +-18 (outside the struts at |Z| 10..12), nuts on top of the small plate.
#  Struts: two 20 x 2 mm walls at Z +-10..12, 61 mm long (as before).
# The chassis is first restored to its state before build_bracket_v2 (removes the X +-6 holes / pockets), then the new holes
# are added. Backups of everything replaced go to backup_before_bracket_v3.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
Add-Type -ReferencedAssemblies $refs -TypeDefinition @"
using System; using SolidWorks.Interop.sldworks; using SolidWorks.Interop.swconst;
public static class AsmEdit3 {
  public static string DeleteComp(ModelDoc2 doc, string comp) {
    string title = System.IO.Path.GetFileNameWithoutExtension(doc.GetPathName());
    doc.ClearSelection2(true);
    if (!doc.Extension.SelectByID2(comp + "@" + title, "COMPONENT", 0, 0, 0, false, 0, null, 0)) return "select " + comp + " FAILED";
    bool ok = doc.Extension.DeleteSelection2(0); doc.ForceRebuild3(false);
    return "deleted " + comp + ": " + ok;
  }
  public static double[] Pos(ModelDoc2 doc, string name) {
    foreach (object o in (object[])((AssemblyDoc)doc).GetComponents(true)) {
      Component2 c = (Component2)o; if (c.Name2 != name) continue;
      double[] t = (double[])c.Transform2.ArrayData; return new double[] { t[9] * 1000, t[10] * 1000, t[11] * 1000 };
    }
    return null;
  }
  public static string[] Names(ModelDoc2 doc) {
    var l = new System.Collections.Generic.List<string>();
    foreach (object o in (object[])((AssemblyDoc)doc).GetComponents(true)) l.Add(((Component2)o).Name2);
    l.Sort(); return l.ToArray();
  }
}
"@
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$ch = Join-Path $np "arduino chassis revC light.SLDPRT"
$chOld = Join-Path $PSScriptRoot "backup_before_bracket_v2\arduino chassis revC light.SLDPRT"
$holdSrc = Join-Path $np "kit 18650 holder screw mount.SLDPRT"
$hold3 = Join-Path $np "kit 18650 holder screw mount v3.SLDPRT"
$br3 = Join-Path $np "battery drop bracket v3.SLDPRT"
$cap = Join-Path $np "M3x8 socket head screw.SLDPRT"
$flat = Join-Path $np "M3x10 flat head screw.SLDPRT"
$nut = Join-Path $np "M3 hex nut.SLDPRT"
$asm = Join-Path $np "walker assy revD.SLDASM"
$bak = Join-Path $PSScriptRoot "backup_before_bracket_v3"; New-Item -ItemType Directory -Force $bak | Out-Null
foreach ($f in $ch, $asm) { if (-not (Test-Path (Join-Path $bak (Split-Path $f -Leaf)))) { Copy-Item $f $bak } }   # keep the FIRST backup on reruns
if (-not (Test-Path $chOld)) { throw "missing $chOld" }
Copy-Item $chOld $ch -Force                       # back to the chassis before the v2 holes
function mm([double[]]$v) { ,($v | ForEach-Object { $_ / 1000.0 }) }
function hexpts([double]$cx, [double]$cz, [double]$af) {
  $r = $af / [Math]::Sqrt(3); $p = New-Object System.Collections.Generic.List[double]
  for ($i = 0; $i -lt 6; $i++) { $a = $i * [Math]::PI / 3; $p.Add(($cx + $r * [Math]::Cos($a)) / 1000); $p.Add(-($cz + $r * [Math]::Sin($a)) / 1000) }
  ,$p.ToArray()
}
$XT = 20.0; $ZB = 18.0; $AF = 5.7; $DEP = 2.5; $STRUT = 61.0; $tTop = 3.0; $tBot = 3.0
$log = @("chassis restored from $chOld")
[SwTools]::Connect($false) | Out-Null
try {
  # ---------------- chassis: 2 clearance holes + 2 flush nut pockets at X +-20, Z 0
  $d = [SwTools]::OpenEditable($ch)
  $log += "chassis (restored): " + [SwBuild]::Report($d)
  $log += [SwBuild]::HolesThrough($d, (mm @($XT, 0, 3.4,  -$XT, 0, 3.4)), "Bracket screw holes M3")
  foreach ($sx in 1, -1) { $log += [SwBuild]::PolyCutY($d, (hexpts ($sx * $XT) 0 $AF), -$DEP / 1000, 0.001, "M3 nut pocket $sx") }
  $log += "chassis after: " + [SwBuild]::Report($d)
  $log += [SwBuild]::SetAbs($d); $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "chassis_revC_light")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "chassis_revC_light.stl"))
  [SwTools]::CloseAll()

  # ---------------- bracket v3. Frame: Y 0 = long plate top (against the floor), everything below.
  # Small plate first (first feature: no merge check), then the long plate and the struts.
  $log += [SwBuild]::NewPartFile($br3); $d = [SwTools]::OpenEditable($br3)
  $yA = -($tTop + $STRUT); $yB = $yA - $tBot
  $log += [SwBuild]::PolyExtrudeM($d, (mm @(-10, -22.5, 10, -22.5, 10, 22.5, -10, 22.5)), $yA / 1000, $yB / 1000, "Small plate (battery)", $true)
  # 64 mm long: at 70 mm its end clipped the XT30 connector / plug hanging through the floor at X -34..-40
  $log += [SwBuild]::RectsTop($d, (mm @(-32, -11, 32, 11)), $tTop / 1000, $true, "Long plate (chassis)")
  $log += [SwBuild]::RectsTop($d, (mm @(-10, 10, 10, 12,  -10, -12, 10, -10)), ($tTop + $STRUT) / 1000, $true, "Struts")
  $log += [SwBuild]::HolesThrough($d, (mm @($XT, 0, 3.4,  -$XT, 0, 3.4)), "Chassis M3 holes")
  $log += [SwBuild]::HolesThrough($d, (mm @(0, $ZB, 3.4,  0, -$ZB, 3.4)), "Battery M3 holes")
  $log += [SwBuild]::SetAbs($d)
  $log += "BRACKET v3: " + [SwBuild]::ComOf($d) + " | " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "drop_bracket_v3")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "drop_bracket_v3.stl"))
  [SwTools]::CloseAll()

  # ---------------- holder v3: countersunk M3 holes at part X +-18 (the holder runs fore-aft in the assembly)
  Copy-Item $holdSrc $hold3 -Force
  $d = [SwTools]::OpenEditable($hold3)
  foreach ($sx in 1, -1) { $log += [SwBuild]::ConeCutDownTop($d, ($sx * $ZB) / 1000, 0, 0.0017, 0.0015, 45, "Countersunk M3 hole $sx") }
  $log += "HOLDER v3: " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportStl($d, (Join-Path $np "holder_screw_v3.stl"))
  [SwTools]::CloseAll()

  # ---------------- rev D assembly
  $a = [SwTools]::OpenEditable($asm)
  $o = [AsmEdit3]::Pos($a, "arduino chassis revC light-1"); $X0 = $o[0]; $Y0 = $o[1]; $Z0 = $o[2]
  foreach ($c in ([AsmEdit3]::Names($a) | Where-Object { $_ -like "M3*" })) { $log += [AsmEdit3]::DeleteComp($a, $c) }
  $names = [AsmEdit3]::Names($a)
  $brName = $names | Where-Object { $_ -like "battery drop bracket*" } | Select-Object -First 1
  $hoName = $names | Where-Object { $_ -like "kit 18650 holder screw mount*" } | Select-Object -First 1
  if ($brName -ne "battery drop bracket v3-1") { $log += [SwBuild]::Replace($a, $brName, $br3) } else { $log += "bracket already v3 (geometry reloads from the rebuilt file)" }
  if ($hoName -ne "kit 18650 holder screw mount v3-1") { $log += [SwBuild]::Replace($a, $hoName, $hold3) } else { $log += "holder already v3" }
  $I = [double[]]@(1, 0, 0, 0, 1, 0, 0, 0, 1)
  $yFb = $Y0 - 5.0; $yHold = $yFb - $tTop - $STRUT - $tBot; $ySmallTop = $yHold + $tBot
  $toAdd = @(
    @($cap,  $XT, ($yFb - $tTop), 0),   @($cap,  -$XT, ($yFb - $tTop), 0),
    @($nut,  $XT, ($Y0 - $DEP), 0),     @($nut,  -$XT, ($Y0 - $DEP), 0),
    @($flat, 0, ($yHold - 1.5), $ZB),   @($flat, 0, ($yHold - 1.5), -$ZB),
    @($nut,  0, $ySmallTop, $ZB),       @($nut,  0, $ySmallTop, -$ZB))
  foreach ($t in $toAdd) {
    $r = [SwBuild]::Add($a, $t[0], ($X0 + $t[1]) / 1000, ($t[2] + 3) / 1000, ($Z0 + $t[3]) / 1000); $log += $r
    $log += [SwBuild]::Place($a, ($r -replace '^added ', ''), $I, ($X0 + $t[1]) / 1000, $t[2] / 1000, ($Z0 + $t[3]) / 1000)
  }
  $log += "holder base top Y $('{0:F1}' -f $yHold) (battery centre $('{0:F1}' -f (910.61 - ($yHold - 9.9))) mm below the hip)"
  $log += "components: " + ([AsmEdit3]::Names($a) -join ', ')
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwBuild]::Save($a)
  [SwTools]::CloseAll()
  $log += [SwTools]::ExportStlFine($ch, (Join-Path $root "STL for printing\arduino chassis revC light (print 1).stl"))
  $log += [SwTools]::ExportStlFine($br3, (Join-Path $root "STL for printing\battery drop bracket v3 (print 1).stl"))
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "build_bracket_v3_log.txt")
