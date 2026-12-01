# relabel_108D.ps1 - the engraved part number of 108-D: "108 C" -> "108 D" (2026-11-30, user: "alter the part number to 108-D").
# 108-D was made by the user in SolidWorks from 108-C (screw holes moved 2 mm); the label feature came along unchanged.
# Works in the open SolidWorks (the user's) or starts a hidden one. Changes the sketch text of the label cut, renames the
# feature, rebuilds, saves the part and writes the print file.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
Add-Type -Path "$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll"
$src = @"
using System; using System.Runtime.InteropServices; using SolidWorks.Interop.sldworks; using SolidWorks.Interop.swconst;
public static class Relabel {
  public static string Run(string path, string oldT, string newT, string stl1, string stl2) {
    SldWorks app; bool mine = false; string log = "";
    try { app = (SldWorks)Marshal.GetActiveObject("SldWorks.Application"); log += "attached to the open SolidWorks\n"; }
    catch { app = (SldWorks)Activator.CreateInstance(Type.GetTypeFromProgID("SldWorks.Application")); app.Visible = false; mine = true; log += "started a hidden SolidWorks\n"; }
    int e = 0, w = 0;
    ModelDoc2 doc = (ModelDoc2)app.GetOpenDocumentByName(path); bool wasOpen = doc != null;
    if (doc == null) doc = (ModelDoc2)app.OpenDoc6(path, (int)swDocumentTypes_e.swDocPART, (int)swOpenDocOptions_e.swOpenDocOptions_Silent, "", ref e, ref w);
    if (doc == null) return log + "could not open " + path + " (error " + e + ")";
    log += (wasOpen ? "the part was open already" : "opened the part") + "\n";
    int changed = 0; Feature f = (Feature)doc.FirstFeature();
    while (f != null) {
      Feature sf = (Feature)f.GetFirstSubFeature();
      while (sf != null) {
        if (sf.GetTypeName2() == "ProfileFeature") {
          Sketch sk = (Sketch)sf.GetSpecificFeature2(); object[] ts = (object[])sk.GetSketchTextSegments();
          if (ts != null) foreach (object o in ts) {
            SketchText st = (SketchText)o; string t = st.Text;
            log += "feature '" + f.Name + "': sketch text '" + t + "'";
            if (t == oldT) {
              doc.ClearSelection2(true); sf.Select2(false, 0); doc.EditSketch();
              Sketch ask = (Sketch)doc.SketchManager.ActiveSketch; object[] ats = (object[])ask.GetSketchTextSegments();
              foreach (object ao in ats) { SketchText ast = (SketchText)ao; if (ast.Text == oldT) { ast.Text = newT; changed++; } }
              doc.SketchManager.InsertSketch(true);
              f.Name = "Part number " + newT.Replace(' ', '-'); log += " -> '" + newT + "', feature renamed '" + f.Name + "'";
            }
            log += "\n";
          }
        }
        sf = (Feature)sf.GetNextSubFeature();
      }
      f = (Feature)f.GetNextFeature();
    }
    if (changed == 0) return log + "NO sketch text '" + oldT + "' found: nothing changed";
    bool ok = doc.ForceRebuild3(false); log += "rebuild " + (ok ? "ok" : "FAILED") + "\n";
    Feature g = (Feature)doc.FirstFeature(); int bad = 0;
    while (g != null) { if (g.GetErrorCode() != 0) { bad++; log += "feature error: " + g.Name + " code " + g.GetErrorCode() + "\n"; } g = (Feature)g.GetNextFeature(); }
    log += bad + " feature errors\n";
    bool sv = doc.Save3((int)swSaveAsOptions_e.swSaveAsOptions_Silent, ref e, ref w); log += "saved the part: " + sv + "\n";
    foreach (string s in new string[] { stl1, stl2 }) {
      bool x = doc.Extension.SaveAs(s, 0, (int)swSaveAsOptions_e.swSaveAsOptions_Silent | (int)swSaveAsOptions_e.swSaveAsOptions_Copy, null, ref e, ref w);
      log += "STL " + (x ? "written: " : "FAILED: ") + s + "\n";
    }
    if (!wasOpen) app.CloseDoc(doc.GetTitle());
    if (mine) app.ExitApp();
    return log;
  }
}
"@
Add-Type -TypeDefinition $src -ReferencedAssemblies "$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll"
$np = "$PSScriptRoot\new_parts"; $root = (Resolve-Path "$PSScriptRoot\..\..").Path
$log = [Relabel]::Run("$np\108-D support leg round ring screws moved over 2mm.SLDPRT", "108 C", "108 D",
  "$np\108-D support leg round ring screws moved over 2mm.STL", "$root\STL for printing\108-D support leg screws moved 2 mm (print 1).STL")
$log; $log | Out-File "$PSScriptRoot\relabel_108D_log.txt" -Encoding utf8
