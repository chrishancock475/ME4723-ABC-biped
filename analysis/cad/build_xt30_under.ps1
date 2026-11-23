# build_xt30_under.ps1 - XT30 battery connector moved to the UNDERSIDE of the Nano Motor Carrier so the battery lead
# plugs in from below, and an opening in the chassis floor under it.
#  1. Finds the XT30 body in "Arduino Nano Motor Carrier ABX00041.SLDPRT" (the tallest component, 12.6 mm; board file:
#     Altium x 7.58..17.98, y 0.25..5.55 -> part X = y - 40, Z = 25 - x) and checks the two agree.
#  2. Copy "Arduino Nano Motor Carrier ABX00041 XT30 under.SLDPRT": that body deleted, a 12.6 mm XT30 block added on the
#     other side of the board (part frame: component side -Y, board Y 0..1.6, so the block is Y 1.6..14.2).
#  3. "arduino chassis revC light" (used by rev D; backup first): opening through the floor under the connector, with
#     plug clearance, stopping short of the corner standoff (|Z| >= 18.6) and the side wall (|X| = 41).
#  4. Rev D assembly: carrier swapped for the copy, mates + interference, views, save; print STL re-exported.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
Add-Type -ReferencedAssemblies $refs -TypeDefinition @"
using System; using System.Text; using SolidWorks.Interop.sldworks; using SolidWorks.Interop.swconst;
public static class Xt {
  // feature whose faces reach lowest in part Y (the tallest component on the -Y component side); box in mm
  public static object[] Tallest(ModelDoc2 doc) {
    Feature best = null; double bestY = 1e9; double[] bb = null;
    Feature f = (Feature)doc.FirstFeature();
    while (f != null) {
      object[] faces = null; try { faces = (object[])f.GetFaces(); } catch { }
      if (faces != null && faces.Length > 0) {
        double[] b = { 1e9, 1e9, 1e9, -1e9, -1e9, -1e9 };
        foreach (object o in faces) { double[] fb = (double[])((Face2)o).GetBox(); for (int k = 0; k < 3; k++) { b[k] = Math.Min(b[k], fb[k]); b[k + 3] = Math.Max(b[k + 3], fb[k + 3]); } }
        if (b[1] < bestY) { bestY = b[1]; best = f; bb = b; }
      }
      f = (Feature)f.GetNextFeature();
    }
    if (best == null) return null;
    return new object[] { best.Name, best.GetTypeName2(), bb[0]*1000, bb[3]*1000, bb[1]*1000, bb[4]*1000, bb[2]*1000, bb[5]*1000 };
  }
  public static string Delete(ModelDoc2 doc, string name) {
    Feature f = (Feature)((PartDoc)doc).FeatureByName(name); if (f == null) return name + " NOT FOUND";
    doc.ClearSelection2(true); f.Select2(false, 0);
    bool ok = doc.Extension.DeleteSelection2((int)swDeleteSelectionOptions_e.swDelete_Absorbed);
    doc.ForceRebuild3(false); return "deleted " + name + ": " + ok;
  }
}
"@
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$car = Join-Path $np "Arduino Nano Motor Carrier ABX00041.SLDPRT"
$car2 = Join-Path $np "Arduino Nano Motor Carrier ABX00041 XT30 under.SLDPRT"
$ch = Join-Path $np "arduino chassis revC light.SLDPRT"
$asm = Join-Path $np "walker assy revD.SLDASM"
$bak = Join-Path $PSScriptRoot "backup_before_xt30"; New-Item -ItemType Directory -Force $bak | Out-Null
Copy-Item $ch, $asm $bak -Force
function mm([double[]]$v) { ,($v | ForEach-Object { $_ / 1000.0 }) }
$CLR = 1.0        # plug clearance around the connector body in the floor opening [mm]
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  # 1. find the XT30 in the carrier part
  $d = [SwTools]::OpenReadOnly($car)
  $t = [Xt]::Tallest($d)
  [SwTools]::CloseAll()
  $log += "tallest component: $($t[0]) <$($t[1])>  part X $('{0:F2}' -f $t[2])..$('{0:F2}' -f $t[3])  Y $('{0:F2}' -f $t[4])..$('{0:F2}' -f $t[5])  Z $('{0:F2}' -f $t[6])..$('{0:F2}' -f $t[7]) mm"
  $log += "board file predicts: part X -39.75..-34.45, Z 7.02..17.42, Y -12.60..2.90"
  $ok = [math]::Abs($t[2] + 39.75) -lt 0.3 -and [math]::Abs($t[3] + 34.45) -lt 0.3 -and [math]::Abs($t[6] - 7.02) -lt 0.3 -and [math]::Abs($t[7] - 17.42) -lt 0.3
  if (-not $ok) { throw "the tallest body does not match the XT30 footprint - stopping before any change" }
  $xa = $t[2]; $xb = $t[3]; $za = $t[6]; $zb = $t[7]

  # 2. carrier copy with the XT30 on the underside
  Copy-Item $car $car2 -Force
  $d = [SwTools]::OpenEditable($car2)
  $log += [Xt]::Delete($d, $t[0])
  $foot = mm @($xa, $za, $xb, $za, $xb, $zb, $xa, $zb)
  $xy = @(); for ($i = 0; $i -lt 8; $i += 2) { $xy += $foot[$i]; $xy += -$foot[$i + 1] }     # Top Plane sketch y = -Z
  $log += [SwBuild]::PolyExtrudeM($d, [double[]]$xy, 0.0016, 0.0142, "XT30 underside", $false)
  $log += "CARRIER copy: " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d); [SwTools]::CloseAll()

  # 3. chassis floor opening. Carrier is flipped 180 deg about X in the assembly: chassis X = part X, chassis Z = -part Z.
  $cx0 = $xa - $CLR; $cx1 = $xb + $CLR; $cz0 = -$zb - $CLR; $cz1 = -$za + $CLR
  $cx0 = [math]::Max($cx0, -40.6)                        # keep 0.4 mm of floor along the side wall (inner face X -41)
  $cz0 = [math]::Max($cz0, -18.3)                        # stop 0.3 mm short of the corner standoff (Z -18.6)
  $log += "floor opening (chassis frame): X $('{0:F2}' -f $cx0)..$('{0:F2}' -f $cx1), Z $('{0:F2}' -f $cz0)..$('{0:F2}' -f $cz1) mm"
  $d = [SwTools]::OpenEditable($ch)
  $v0 = [SwBuild]::Report($d); $log += "before: $v0"
  $log += [SwBuild]::PolyCutBoth($d, (mm @($cx0, $cz0, $cx1, $cz0, $cx1, $cz1, $cx0, $cz1)), 0.0055, 0.0002, "XT30 floor opening")
  $log += "after: " + [SwBuild]::Report($d)
  $log += [SwBuild]::SetAbs($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "chassis_revC_light")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "chassis_revC_light.stl"))
  [SwTools]::CloseAll()
  $log += [SwTools]::ExportStlFine($ch, (Join-Path $root "STL for printing\arduino chassis revC light (print 1).stl"))
  [SwTools]::CloseAll()

  # 4. rev D: carrier swapped for the copy
  $a = [SwTools]::OpenEditable($asm)
  $log += [SwBuild]::Replace($a, "Arduino Nano Motor Carrier ABX00041-1", $car2)
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwBuild]::Save($a)
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "build_xt30_under_log.txt")
