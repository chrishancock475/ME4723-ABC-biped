# delete_wall_holes.ps1 - remove the team's "Cut-Extrude2" (two 3.3 mm holes at Z +-5, Y 19.15 below the hip-servo
# windows, through both side walls) from "arduino chassis revC light" (used by rev D). Backup first; then re-export the
# print STL, refresh the rev D assembly and re-check interference.
param([string]$feature = "Cut-Extrude2")
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
Add-Type -ReferencedAssemblies $refs -TypeDefinition @"
using System; using System.Text; using SolidWorks.Interop.sldworks; using SolidWorks.Interop.swconst;
public static class FeatTools {
  public static string Describe(ModelDoc2 doc, string name) {
    Feature f = (Feature)((PartDoc)doc).FeatureByName(name); if (f == null) return name + " NOT FOUND";
    var sb = new StringBuilder(name + " <" + f.GetTypeName2() + ">");
    object[] faces = (object[])f.GetFaces();
    if (faces != null) foreach (object o in faces) {
      Surface s = (Surface)((Face2)o).GetSurface(); double[] b = (double[])((Face2)o).GetBox();
      if (s.IsCylinder()) { double[] p = (double[])s.CylinderParams;
        sb.AppendFormat("\n  cylinder r {0:F2} mm, axis ({1:F1},{2:F1},{3:F1}), box X {4:F1}..{5:F1} Y {6:F1}..{7:F1} Z {8:F1}..{9:F1}",
          p[6]*1000, p[3], p[4], p[5], b[0]*1000, b[3]*1000, b[1]*1000, b[4]*1000, b[2]*1000, b[5]*1000); }
      else sb.AppendFormat("\n  face box X {0:F1}..{1:F1} Y {2:F1}..{3:F1} Z {4:F1}..{5:F1}", b[0]*1000, b[3]*1000, b[1]*1000, b[4]*1000, b[2]*1000, b[5]*1000);
    }
    object[] kids = (object[])f.GetChildren();
    sb.Append("\n  children: " + (kids == null ? "none" : kids.Length.ToString()));
    return sb.ToString();
  }
  public static string Delete(ModelDoc2 doc, string name) {
    Feature f = (Feature)((PartDoc)doc).FeatureByName(name); if (f == null) return name + " NOT FOUND";
    doc.ClearSelection2(true); f.Select2(false, 0);
    bool ok = doc.Extension.DeleteSelection2((int)swDeleteSelectionOptions_e.swDelete_Absorbed);
    doc.ForceRebuild3(false);
    return "deleted " + name + " (with its sketch): " + ok;
  }
}
"@
$np = Join-Path $PSScriptRoot "new_parts"
$root = Split-Path (Split-Path $PSScriptRoot)
$ch = Join-Path $np "arduino chassis revC light.SLDPRT"
$asm = Join-Path $np "walker assy revD.SLDASM"
$bak = Join-Path $PSScriptRoot "backup_before_wall_holes"; New-Item -ItemType Directory -Force $bak | Out-Null
Copy-Item $ch $bak -Force
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  $d = [SwTools]::OpenEditable($ch)
  $log += "before: " + [SwBuild]::Report($d)
  $log += [FeatTools]::Describe($d, $feature)
  $log += [FeatTools]::Delete($d, $feature)
  $log += "after: " + [SwBuild]::Report($d)
  $log += [SwBuild]::SetAbs($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $np, "chassis_revC_light")
  $log += [SwTools]::ExportStl($d, (Join-Path $np "chassis_revC_light.stl"))
  [SwTools]::CloseAll()
  $log += [SwTools]::ExportStlFine($ch, (Join-Path $root "STL for printing\arduino chassis revC light (print 1).stl"))
  [SwTools]::CloseAll()
  $a = [SwTools]::OpenEditable($asm)
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwBuild]::Save($a)
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "delete_wall_holes_log.txt")
