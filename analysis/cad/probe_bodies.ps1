# probe_bodies.ps1 - read-only: solid bodies of the thigh versions (is the loose peg in the window everywhere?)
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) -ReferencedAssemblies $refs
Add-Type -ReferencedAssemblies $refs -TypeDefinition @"
using System; using System.Text; using SolidWorks.Interop.sldworks; using SolidWorks.Interop.swconst;
public static class PB {
  public static string Bodies(object appO, string path) {
    SldWorks app = (SldWorks)appO; int e = 0, w = 0; var sb = new StringBuilder(System.IO.Path.GetFileName(path) + ":");
    ModelDoc2 d = app.OpenDoc6(path, 1, 1 | 2, "", ref e, ref w); if (d == null) return sb + " open failed " + e;
    object[] bs = (object[])((PartDoc)d).GetBodies2(0, true);
    foreach (object o in bs) { Body2 b = (Body2)o; double[] x = (double[])b.GetBodyBox();
      sb.AppendFormat(" [{0} faces, box ({1:F1},{2:F1},{3:F1})-({4:F1},{5:F1},{6:F1})]", b.GetFaceCount(), x[0]*1000, x[1]*1000, x[2]*1000, x[3]*1000, x[4]*1000, x[5]*1000); }
    Feature f = (Feature)d.FirstFeature(); var fl = new StringBuilder();
    while (f != null) { string t = f.GetTypeName2(); if (t != "ProfileFeature" && !t.Contains("Folder") && t != "RefPlane" && t != "OriginProfileFeature" && t != "MaterialFolder") fl.Append(f.Name + "(" + t + ") "); f = (Feature)f.GetNextFeature(); }
    app.CloseDoc(d.GetTitle());
    return sb + "\n   features: " + fl;
  }
}
"@
[SwTools]::Connect($false) | Out-Null
$np = Join-Path $PSScriptRoot "new_parts"
try {
  foreach ($f in "thigh linkage opt.SLDPRT", "104-B thigh linkage opt.SLDPRT", "104-C thigh linkage M2 horn.SLDPRT") { [PB]::Bodies([SwTools]::App, (Join-Path $np $f)) }
  Get-ChildItem "C:\Users\drago\Documents\capstone 3d printed parts" -Recurse -Filter "thigh linkage*.SLDPRT" | ForEach-Object { [PB]::Bodies([SwTools]::App, $_.FullName) }
} finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
