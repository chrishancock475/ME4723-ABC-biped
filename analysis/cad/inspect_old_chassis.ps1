# inspect_old_chassis.ps1 - views, STL and feature/sketch report of the team's closed-floor chassis (read-only open)
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
Add-Type -ReferencedAssemblies $refs -TypeDefinition @"
using System; using System.Text; using SolidWorks.Interop.sldworks; using SolidWorks.Interop.swconst;
public static class SketchDump {
  public static string Dump(ModelDoc2 doc) {
    var sb = new StringBuilder();
    Feature f = (Feature)doc.FirstFeature();
    while (f != null) {
      string tn = f.GetTypeName2();
      if (tn == "ProfileFeature") {
        Sketch sk = (Sketch)f.GetSpecificFeature2();
        sb.AppendLine("[" + f.Name + "]");
        object[] segs = (object[])sk.GetSketchSegments();
        if (segs != null) foreach (object o in segs) {
          SketchSegment s = (SketchSegment)o;
          if (s.GetType() == (int)swSketchSegments_e.swSketchLINE) {
            SketchLine l = (SketchLine)s; SketchPoint a = (SketchPoint)l.GetStartPoint2(), b = (SketchPoint)l.GetEndPoint2();
            sb.AppendLine(String.Format("  line ({0:F2},{1:F2})-({2:F2},{3:F2})", a.X*1000, a.Y*1000, b.X*1000, b.Y*1000));
          } else if (s.GetType() == (int)swSketchSegments_e.swSketchARC) {
            SketchArc c = (SketchArc)s; SketchPoint p = (SketchPoint)c.GetCenterPoint2();
            sb.AppendLine(String.Format("  arc c({0:F2},{1:F2}) r {2:F2}", p.X*1000, p.Y*1000, c.GetRadius()*1000));
          }
        }
      } else sb.AppendLine(f.Name + " <" + tn + ">");
      f = (Feature)f.GetNextFeature();
    }
    return sb.ToString();
  }
}
"@
$src = "C:\Users\drago\Documents\capstone 3d printed parts\arduino chassis.SLDPRT"
$out = Join-Path $PSScriptRoot "old_chassis_inspect"; New-Item -ItemType Directory -Force $out | Out-Null
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  $d = [SwTools]::OpenReadOnly($src)
  $log += [SketchDump]::Dump($d)
  $log += [SwTools]::ExportViews($d, $out, "old_chassis")
  $log += [SwTools]::ExportStl($d, (Join-Path $out "old_chassis.stl"))
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $out "old_chassis_report.txt")
