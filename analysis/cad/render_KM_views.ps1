# render_KM_views.ps1 - the isometric/bottom/front/right views of thigh 104-K and shin 105-M, in the same style as the
# other label_<part>_*.png images (2026-12-11, user: "make sure the report says 104-K for the thigh. figure 10.1 still
# shows the rev J"). Opens each part read-only, exports the views as copies, closes it; nothing is saved.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
Add-Type -Path "$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll"
$src = @"
using System; using System.Runtime.InteropServices; using SolidWorks.Interop.sldworks; using SolidWorks.Interop.swconst;
public static class RenderKM {
  public static string Run(string dir, string[] parts, string[] names) {
    SldWorks app; bool mine = false; string log = "";
    try { app = (SldWorks)Marshal.GetActiveObject("SldWorks.Application"); log += "attached to the open SolidWorks\n"; }
    catch { app = (SldWorks)Activator.CreateInstance(Type.GetTypeFromProgID("SldWorks.Application")); app.Visible = false; mine = true; log += "started a hidden SolidWorks\n"; }
    for (int i = 0; i < parts.Length; i++) {
      string path = System.IO.Path.Combine(dir, parts[i]); int e = 0, w = 0;
      ModelDoc2 doc = (ModelDoc2)app.GetOpenDocumentByName(path); bool wasOpen = doc != null;
      if (doc == null) doc = (ModelDoc2)app.OpenDoc6(path, (int)swDocumentTypes_e.swDocPART,
          (int)swOpenDocOptions_e.swOpenDocOptions_Silent | (int)swOpenDocOptions_e.swOpenDocOptions_ReadOnly, "", ref e, ref w);
      if (doc == null) { log += "could not open " + path + " (error " + e + ")\n"; continue; }
      string[] views = { "*Isometric", "*Bottom", "*Front", "*Right" };
      foreach (string v in views) {
        doc.ShowNamedView2(v, -1); doc.ViewZoomtofit2();
        string f = System.IO.Path.Combine(dir, names[i] + "_" + v.Trim('*').ToLower() + ".png"); int e2 = 0, w2 = 0;
        bool ok = doc.Extension.SaveAs(f, (int)swSaveAsVersion_e.swSaveAsCurrentVersion,
          (int)swSaveAsOptions_e.swSaveAsOptions_Silent | (int)swSaveAsOptions_e.swSaveAsOptions_Copy, null, ref e2, ref w2);
        log += "  " + System.IO.Path.GetFileName(f) + (ok ? " ok" : " FAILED " + e2) + "\n";
      }
      if (!wasOpen) app.CloseDoc(doc.GetTitle());
    }
    if (mine) app.ExitApp();
    return log;
  }
}
"@
Add-Type -TypeDefinition $src -ReferencedAssemblies "$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll"
$dir = Join-Path $PSScriptRoot "new_parts"
$log = [RenderKM]::Run($dir, @("104-K thigh linkage nut wells CF.SLDPRT", "105-M shin left nut wells CF.SLDPRT"), @("label_104-K", "label_105-M"))
$log | Tee-Object (Join-Path $PSScriptRoot "render_KM_views_log.txt")
