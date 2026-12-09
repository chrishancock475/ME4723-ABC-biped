# fab_geometry_revL.ps1 (2026-12-08): the rev L parts (the robot at the Expo, printed in plain ABS); same method as fab_geometry.ps1 - read-only: geometry facts for the fabrication drawings. For each custom part: part box, volume,
# every cylindrical face (radius, axis, centre, face box) and every planar face (normal, offset, box, area) in PART
# coordinates (mm), and an STL in part coordinates for the drawing views. Output: fab/geometry.json + fab/stl/*.stl
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$cs = @"
public static class FG {
  public static string Faces(object appO, string path) {
    SldWorks app = (SldWorks)appO; int e = 0, w = 0;
    ModelDoc2 d = app.OpenDoc6(path, 1, 1 | 2, "", ref e, ref w);
    var sb = new System.Text.StringBuilder();
    double[] b = (double[])((PartDoc)d).GetPartBox(true);
    MassProperty mp = (MassProperty)d.Extension.CreateMassProperty();
    sb.AppendFormat(System.Globalization.CultureInfo.InvariantCulture, "{{\"box\":[{0:F3},{1:F3},{2:F3},{3:F3},{4:F3},{5:F3}],\"volume_cm3\":{6:F3},\"cyl\":[",
      b[0]*1000, b[1]*1000, b[2]*1000, b[3]*1000, b[4]*1000, b[5]*1000, mp.Volume * 1e6);
    var cyl = new List<string>(); var pl = new List<string>();
    foreach (object bo in (object[])((PartDoc)d).GetBodies2(0, true)) foreach (object fo in (object[])((Body2)bo).GetFaces()) {
      Face2 f = (Face2)fo; Surface s = (Surface)f.GetSurface(); double[] fb = (double[])f.GetBox();
      string box = string.Format(System.Globalization.CultureInfo.InvariantCulture, "[{0:F3},{1:F3},{2:F3},{3:F3},{4:F3},{5:F3}]", fb[0]*1000, fb[1]*1000, fb[2]*1000, fb[3]*1000, fb[4]*1000, fb[5]*1000);
      if (s.IsCylinder()) {
        double[] p = (double[])s.CylinderParams;
        cyl.Add(string.Format(System.Globalization.CultureInfo.InvariantCulture, "{{\"r\":{0:F3},\"pt\":[{1:F3},{2:F3},{3:F3}],\"ax\":[{4:F4},{5:F4},{6:F4}],\"box\":{7},\"inner\":{8}}}",
          p[6]*1000, p[0]*1000, p[1]*1000, p[2]*1000, p[3], p[4], p[5], box, f.FaceInSurfaceSense() ? "false" : "true"));
      } else if (s.IsPlane()) {
        double[] p = (double[])s.PlaneParams;
        pl.Add(string.Format(System.Globalization.CultureInfo.InvariantCulture, "{{\"n\":[{0:F4},{1:F4},{2:F4}],\"box\":{3},\"area\":{4:F2}}}", p[0], p[1], p[2], box, f.GetArea()*1e6));
      }
    }
    sb.Append(string.Join(",", cyl)); sb.Append("],\"plane\":["); sb.Append(string.Join(",", pl)); sb.Append("]}");
    app.CloseDoc(d.GetTitle());
    return sb.ToString();
  }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + $cs) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"; $fab = Join-Path $PSScriptRoot "fab"; New-Item -ItemType Directory -Force (Join-Path $fab "stl") | Out-Null
$parts = [ordered]@{
  "101-K" = "101-K arduino chassis nut pockets"; "102-G" = "102-G battery drop bracket nut bosses"
  "104-K" = "104-K thigh linkage nut wells CF"; "105-M" = "105-M shin left nut wells CF"; "111-C" = "111-C shin right nut wells CF"
  "106-D" = "106-D hip support body left nut pockets"; "107-D" = "107-D hip support body right nut pockets"
  "109-D" = "109-D knee support body left nut pockets"; "110-D" = "110-D knee support body right nut pockets" }
$json = @(); $log = @()
[SwTools]::Connect($false) | Out-Null
try {
  foreach ($k in $parts.Keys) {
    $p = Join-Path $np "$($parts[$k]).SLDPRT"
    $json += "`"$k`":" + [FG]::Faces([SwTools]::App, $p)
    $log += [SwTools]::ExportStlFine($p, (Join-Path $fab "stl\$k.stl"))
  }
} catch { $log += "ERROR: $_" } finally { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() }
"{" + ($json -join ",`n") + "}" | Out-File (Join-Path $fab "geometry_revL.json") -Encoding ascii
$log
