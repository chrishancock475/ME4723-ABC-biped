# build_bracket_v2.ps1 - two-screw joints for the battery drop bracket (rev D), all M3 (3.4 mm clearance holes):
#  TOP (bracket -> chassis): 2 x M3x8 socket head screws from BELOW through the bracket flange at X +-6, Z 0 into M3 nuts
#      sitting FLUSH in hex pockets (5.7 mm across flats, 2.5 mm deep) in the top (inside) of the chassis floor.
#      The heads sit in the gap between the struts; a 2.5 mm hex key reaches them from below through matching
#      3.4 mm holes in the platform (or from the side of the open strut channel).
#  BOTTOM (bracket -> battery holder): 2 x M3x10 countersunk screws from inside the holder up through holder base and
#      platform at Z +-20 (8 mm OUTSIDE the struts), nuts on top of the platform where they can be reached.
# Chassis frame (mm): X lateral, Y up (floor top = 0, underside -5), Z fore-aft. The centre floor rib (|Z| < 7) is full
# thickness there; the old centre hole (X 0, Z 0) is left as it is.
# Writes: chassis "arduino chassis revC light" (in place, backed up), new parts "battery drop bracket v2",
# "kit 18650 holder screw mount v2", "M3x8 socket head screw"; rev D assembly (backed up) updated.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
Add-Type -ReferencedAssemblies $refs -TypeDefinition @"
using System; using SolidWorks.Interop.sldworks; using SolidWorks.Interop.swconst;
public static class AsmEdit {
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
  public static string Names(ModelDoc2 doc) {
    var l = new System.Collections.Generic.List<string>();
    foreach (object o in (object[])((AssemblyDoc)doc).GetComponents(true)) l.Add(((Component2)o).Name2);
    l.Sort(); return string.Join(", ", l);
  }
}
"@
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$ch = Join-Path $np "arduino chassis revC light.SLDPRT"
$holdSrc = Join-Path $np "kit 18650 holder screw mount.SLDPRT"
$hold2 = Join-Path $np "kit 18650 holder screw mount v2.SLDPRT"
$br2 = Join-Path $np "battery drop bracket v2.SLDPRT"
$cap = Join-Path $np "M3x8 socket head screw.SLDPRT"
$flat = Join-Path $np "M3x10 flat head screw.SLDPRT"
$nut = Join-Path $np "M3 hex nut.SLDPRT"
$asm = Join-Path $np "walker assy revD.SLDASM"
$bak = Join-Path $PSScriptRoot "backup_before_bracket_v2"; New-Item -ItemType Directory -Force $bak | Out-Null
Copy-Item $ch, $asm $bak -Force
function mm([double[]]$v) { ,($v | ForEach-Object { $_ / 1000.0 }) }
function hexpts([double]$cx, [double]$cz, [double]$af) {   # hexagon (vertex along X) in Top-sketch coords (x, -z), metres
  $r = $af / [Math]::Sqrt(3); $p = New-Object System.Collections.Generic.List[double]
  for ($i = 0; $i -lt 6; $i++) { $a = $i * [Math]::PI / 3; $p.Add(($cx + $r * [Math]::Cos($a)) / 1000); $p.Add(-($cz + $r * [Math]::Sin($a)) / 1000) }
  ,$p.ToArray()
}
$XS = 6.0; $ZB = 20.0; $AF = 5.7; $DEP = 2.5; $STRUT = 61.0; $tFl = 3.0; $tPl = 3.0
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  # ---------------- chassis: 2 clearance holes + 2 flush nut pockets from the floor top
  $d = [SwTools]::OpenEditable($ch)
  $log += "chassis before: " + [SwBuild]::Report($d)
  $log += [SwBuild]::HolesThrough($d, (mm @($XS, 0, 3.4,  -$XS, 0, 3.4)), "Bracket screw holes M3")
  foreach ($sx in 1, -1) { $log += [SwBuild]::PolyCutY($d, (hexpts ($sx * $XS) 0 $AF), -$DEP / 1000, 0.001, "M3 nut pocket $sx") }
  $log += "chassis after: " + [SwBuild]::Report($d)
  $log += [SwBuild]::SetAbs($d); $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "chassis_revC_light")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "chassis_revC_light.stl"))
  [SwTools]::CloseAll()

  # ---------------- bracket v2 (platform first: the first feature needs no merge check)
  $log += [SwBuild]::NewPartFile($br2); $d = [SwTools]::OpenEditable($br2)
  $yTopPl = -($tFl + $STRUT); $yBotPl = $yTopPl - $tPl
  $log += [SwBuild]::PolyExtrudeM($d, (mm @(-11, -35, 11, -35, 11, 35, -11, 35)), $yTopPl / 1000, $yBotPl / 1000, "Platform", $true)
  $log += [SwBuild]::RectsTop($d, (mm @(-10, -13, 10, 13)), $tFl / 1000, $true, "Flange")
  $log += [SwBuild]::RectsTop($d, (mm @(-10, 10, 10, 12,  -10, -12, 10, -10)), ($tFl + $STRUT) / 1000, $true, "Struts")
  # flange holes (through all: the matching platform holes let a 2.5 mm hex key reach the screw heads from below)
  $log += [SwBuild]::HolesThrough($d, (mm @($XS, 0, 3.4,  -$XS, 0, 3.4)), "Flange M3 holes")
  $log += [SwBuild]::HolesThrough($d, (mm @(0, $ZB, 3.4,  0, -$ZB, 3.4)), "Battery M3 holes (outside the struts)")
  $log += [SwBuild]::SetAbs($d)
  $log += "BRACKET v2: " + [SwBuild]::ComOf($d) + " | " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "drop_bracket_v2")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "drop_bracket_v2.stl"))
  [SwTools]::CloseAll()

  # ---------------- holder v2: 2 countersunk M3 holes at part X +-20 (holder runs fore-aft in the assembly)
  Copy-Item $holdSrc $hold2 -Force
  $d = [SwTools]::OpenEditable($hold2)
  foreach ($sx in 1, -1) { $log += [SwBuild]::ConeCutDownTop($d, ($sx * $ZB) / 1000, 0, 0.0017, 0.0015, 45, "Countersunk M3 hole $sx") }
  $log += "HOLDER v2: " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportStl($d, (Join-Path $np "holder_screw_v2.stl"))
  [SwTools]::CloseAll()

  # ---------------- M3 x 8 socket head cap screw: shank Y 0..8 up, head Y 0..-3 (5.5 mm)
  if (-not (Test-Path $cap)) {
    $log += [SwBuild]::NewPartFile($cap); $d = [SwTools]::OpenEditable($cap)
    $log += [SwBuild]::CirclesTop($d, (mm @(0, 0, 1.5)), 0.008, $false, "Shank")
    $log += [SwBuild]::CirclesTop($d, (mm @(0, 0, 2.75)), 0.003, $true, "Head")
    $log += "CAP SCREW: " + [SwBuild]::Report($d); $log += [SwBuild]::Save($d)
    $log += [SwTools]::ExportStl($d, (Join-Path $np "m3x8_cap.stl"))
    [SwTools]::CloseAll()
  }

  # ---------------- rev D assembly
  $a = [SwTools]::OpenEditable($asm)
  $o = [AsmEdit]::Pos($a, "arduino chassis revC light-1"); $X0 = $o[0]; $Y0 = $o[1]; $Z0 = $o[2]
  $log += "components before: " + [AsmEdit]::Names($a)
  foreach ($c in "M3x12 pan head screw-1", "M3 hex nut-1", "M3 hex nut-2", "M3x10 flat head screw-1") { $log += [AsmEdit]::DeleteComp($a, $c) }
  $log += [SwBuild]::Replace($a, "battery drop bracket-1", $br2)
  $log += [SwBuild]::Replace($a, "kit 18650 holder screw mount-1", $hold2)
  $I = [double[]]@(1, 0, 0, 0, 1, 0, 0, 0, 1)
  $yFb = $Y0 - 5.0; $yPlBot = $yFb - $tFl - $STRUT - $tPl; $yPlTop = $yPlBot + $tPl
  $toAdd = @(
    @($cap,  "M3x8 socket head screw",  $XS, ($yFb - $tFl), 0),  @($cap,  "M3x8 socket head screw",  -$XS, ($yFb - $tFl), 0),
    @($nut,  "M3 hex nut",              $XS, ($Y0 - $DEP), 0),    @($nut,  "M3 hex nut",              -$XS, ($Y0 - $DEP), 0),
    @($flat, "M3x10 flat head screw",   0, ($yPlBot - 1.5), $ZB), @($flat, "M3x10 flat head screw",   0, ($yPlBot - 1.5), -$ZB),
    @($nut,  "M3 hex nut",              0, $yPlTop, $ZB),         @($nut,  "M3 hex nut",              0, $yPlTop, -$ZB))
  foreach ($t in $toAdd) {
    $r = [SwBuild]::Add($a, $t[0], ($X0 + $t[2]) / 1000, ($t[3] + 3) / 1000, ($Z0 + $t[4]) / 1000)
    $log += $r
    $name = $r -replace '^added ', ''
    $log += [SwBuild]::Place($a, $name, $I, ($X0 + $t[2]) / 1000, $t[3] / 1000, ($Z0 + $t[4]) / 1000)
  }
  $log += "components after: " + [AsmEdit]::Names($a)
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwBuild]::Save($a)
  [SwTools]::CloseAll()
  $log += [SwTools]::ExportStlFine($ch, (Join-Path $root "STL for printing\arduino chassis revC light (print 1).stl"))
  $log += [SwTools]::ExportStlFine($br2, (Join-Path $root "STL for printing\battery drop bracket v2 (print 1).stl"))
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "build_bracket_v2_log.txt")
