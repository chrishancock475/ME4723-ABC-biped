# probe_geom.ps1 - read-only geometry probe for the fastener work (servo bodies, horn pockets), walker assy revG
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) -ReferencedAssemblies $refs
Add-Type -ReferencedAssemblies $refs -TypeDefinition @"
using System; using System.Text; using SolidWorks.Interop.sldworks; using SolidWorks.Interop.swconst;
public static class Probe {
  public static void Resolve(object d) { ((AssemblyDoc)d).ResolveAllLightWeightComponents(false); }
  static string V(double[] a, int i) { return String.Format("({0:F2},{1:F2},{2:F2})", a[i]*1000, a[i+1]*1000, a[i+2]*1000); }
  public static string Comp(ModelDoc2 doc, string name, bool faces) {
    var sb = new StringBuilder();
    foreach (object o in (object[])((AssemblyDoc)doc).GetComponents(true)) {
      Component2 c = (Component2)o; if (c.Name2 != name) continue;
      double[] t = (double[])c.Transform2.ArrayData;
      sb.AppendLine("=== " + name + " rot " + String.Join(" ", Array.ConvertAll(t, x => x.ToString("F3"))));
      object bi; object[] bodies = (object[])c.GetBodies3((int)swBodyType_e.swAllBodies, out bi);
      if (bodies == null) { sb.AppendLine(" no bodies"); continue; }
      foreach (object bo in bodies) {
        Body2 b = (Body2)bo; double[] bb = (double[])b.GetBodyBox();
        sb.AppendLine(" body type " + b.GetType() + " box(asm) " + V(bb,0) + "-" + V(bb,3) + " faces " + b.GetFaceCount());
        if (!faces) continue;
        foreach (object fo in (object[])b.GetFaces()) {
          Face2 f = (Face2)fo; Surface s = (Surface)f.GetSurface(); double[] fb = (double[])f.GetBox();
          string k = s.IsCylinder() ? "cyl r" + (((double[])s.CylinderParams)[6]*1000).ToString("F2") : s.IsPlane() ? "plane n" + V((double[])s.PlaneParams,0).Replace("(","(") : "other";
          if (s.IsPlane()) { double[] p = (double[])s.PlaneParams; k = String.Format("plane n({0:F2},{1:F2},{2:F2})", p[0], p[1], p[2]); }
          sb.AppendLine("   " + k + " box " + V(fb,0) + "-" + V(fb,3) + " area " + (f.GetArea()*1e6).ToString("F1"));
        }
      }
    }
    return sb.ToString();
  }
  // part-local: every edge of faces whose box lies inside [lo,hi] (mm)
  public static string Edges(object appO, string path, double[] lo, double[] hi) {
    var sb = new StringBuilder(); int e = 0, w = 0;
    SldWorks app = (SldWorks)appO; ModelDoc2 d = app.OpenDoc6(path, 1, 1 | 2, "", ref e, ref w);
    var seen = new System.Collections.Generic.HashSet<int>();
    foreach (object bo in (object[])((PartDoc)d).GetBodies2(0, true)) {
      foreach (object fo in (object[])((Body2)bo).GetFaces()) {
        Face2 f = (Face2)fo; double[] fb = (double[])f.GetBox(); bool inside = true;
        for (int i = 0; i < 3; i++) if (fb[i]*1000 < lo[i] - 0.01 || fb[i+3]*1000 > hi[i] + 0.01) inside = false;
        if (!inside) continue;
        Surface s = (Surface)f.GetSurface();
        string k = s.IsCylinder() ? "cyl r" + (((double[])s.CylinderParams)[6]*1000).ToString("F2") + " c" + V((double[])s.CylinderParams,0) : s.IsPlane() ? "plane" : "other";
        sb.AppendLine(" face " + k + " box " + V(fb,0) + "-" + V(fb,3));
        if (!s.IsPlane()) continue;
        foreach (object eo in (object[])f.GetEdges()) {
          Edge ed = (Edge)eo; Curve cv = (Curve)ed.GetCurve(); CurveParamData cp = ed.GetCurveParams3();
          double[] sp = (double[])cp.StartPoint, ep = (double[])cp.EndPoint;
          string ck = cv.IsCircle() ? "arc r" + (((double[])cv.CircleParams)[6]*1000).ToString("F2") + " c" + V((double[])cv.CircleParams,0) : cv.IsLine() ? "line" : "curve";
          sb.AppendLine("    " + ck + " " + V(sp,0) + " -> " + V(ep,0));
        }
      }
    }
    app.CloseDoc(d.GetTitle());
    return sb.ToString();
  }
}
"@
[SwTools]::Connect($false) | Out-Null
$np = Join-Path $PSScriptRoot "new_parts"
$out = @()
try {
  $a = [SwTools]::OpenReadOnly((Join-Path $np "walker assy revG.SLDASM"))
  [Probe]::Resolve($a)
  $out += [Probe]::Comp($a, "ServoMotor 2-2", $true)
  $out += [Probe]::Comp($a, "ServoMotor 2-3", $false)
  foreach ($c in "ServoMotor 2-5", "ServoMotor 2-6", "104-B thigh linkage opt-1", "104-B thigh linkage opt-2", "105-B shin and foot ch5 opt fillets-1", "105-B shin and foot ch5 opt fillets-2", "101-H arduino chassis revH usb-1", "Arduino Nano Motor Carrier ABX00041 XT30 under-1", "M3 hex nut-11", "M3x8 socket head screw-5", "M3x10 flat head screw-6") { $out += [Probe]::Comp($a, $c, $false) }
  [SwTools]::CloseAll()
  $out += "##### thigh pockets/holes (local)"
  $out += [Probe]::Edges([SwTools]::App, (Join-Path $np "104-B thigh linkage opt.SLDPRT"), [double[]]@(-30, -1, -30), [double[]]@(30, 6, 140))
} catch { $out += "ERROR: $_" } finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$out | Out-File "$PSScriptRoot\probe_geom_log.txt" -Encoding utf8
