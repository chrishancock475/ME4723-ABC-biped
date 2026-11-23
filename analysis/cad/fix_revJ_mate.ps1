# fix_revJ_mate.ps1 - rev J: Concentric2 (left knee servo spline <-> the thigh's loose 6 mm peg at the knee axis) lost its
# reference when 104-C dropped the peg. Replace it by a concentric mate between the same spline face and the thigh's knee-end
# outer arc (r 20 mm, same axis; the face Concentric9 uses for the shin). Backup: cad/backup_before_revJ_mate/.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$cs = @"
public static class FixM {
  static Feature FindMate(ModelDoc2 doc, string name) {
    Feature f = (Feature)doc.FirstFeature();
    while (f != null) {
      if (f.GetTypeName2() == "MateGroup") { Feature m = (Feature)f.GetFirstSubFeature(); while (m != null) { if (m.Name == name) return m; m = (Feature)m.GetNextSubFeature(); } }
      f = (Feature)f.GetNextFeature();
    }
    return null;
  }
  static string Kind(object o) {
    if (o == null) return "null";
    string k = ""; if (o is Face2) k += "Face2 "; if (o is Edge) k += "Edge "; if (o is Vertex) k += "Vertex "; if (o is Feature) k += "Feature(" + ((Feature)o).GetTypeName2() + ") ";
    if (o is Entity) k += "Entity "; if (o is RefAxis) k += "RefAxis "; if (o is SketchSegment) k += "SketchSegment "; if (o is SketchPoint) k += "SketchPoint ";
    return k == "" ? "unknown" : k.Trim();
  }
  // select a mate reference (model edge / face, or a sketch circle in a part, as the servo's spline axis is)
  static bool Sel(object o, bool append) {
    if (o is Entity) return ((Entity)o).Select4(append, null);
    if (o is SketchSegment) return ((SketchSegment)o).Select4(append, null);
    return false;
  }
  public static string Fix(object docO) {
    ModelDoc2 doc = (ModelDoc2)docO; AssemblyDoc asm = (AssemblyDoc)doc; asm.ResolveAllLightWeightComponents(false);
    Feature c2 = FindMate(doc, "Concentric2"), c9 = FindMate(doc, "Concentric9");
    if (c2 == null || c9 == null) return "mates not found";
    object rs = ((Mate2)c2.GetSpecificFeature2()).MateEntity(1).Reference, rk = ((Mate2)c9.GetSpecificFeature2()).MateEntity(0).Reference;
    string kinds = "spline ref: " + Kind(rs) + "; knee ref: " + Kind(rk);
    if (rs == null || rk == null) return "mate entities not found: " + kinds;
    doc.ClearSelection2(true);
    if (!c2.Select2(false, 0)) return "select Concentric2 failed";
    if (!doc.Extension.DeleteSelection2(0)) return "delete Concentric2 failed";
    doc.ClearSelection2(true);
    bool s1 = Sel(rk, false), s2 = Sel(rs, true);
    if (!s1 || !s2) return "could not select the new mate's references (" + kinds + "); Concentric2 already deleted - restore the backup";
    int err;
    Feature nm = (Feature)asm.AddMate5(1, 2, false, 0, 0, 0, 1, 1, 0, 0, 0, false, false, 0, out err);   // concentric, closest
    if (nm == null) return "AddMate5 failed (selected " + s1 + "/" + s2 + ", error " + err + ")";
    nm.Name = "Concentric2 knee servo to knee axis";
    doc.ClearSelection2(true);
    return "Concentric2 replaced: " + nm.Name + " (error " + err + "; " + kinds + ")";
  }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '') + "`n" + $cs) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"; $asm = Join-Path $np "walker assy revJ.SLDASM"
$bk = Join-Path $PSScriptRoot "backup_before_revJ_mate"; New-Item -ItemType Directory -Force $bk | Out-Null; Copy-Item $asm $bk -Force
$log = @("fix_revJ_mate $(Get-Date -Format s) (backup in backup_before_revJ_mate)")
[SwTools]::Connect($false) | Out-Null
try {
  $a = [SwTools]::OpenEditable($asm)
  $log += [FixM]::Fix($a)
  $log += [SwBuild]::MateErrors($a)
  $log += [SwBuild]::Interference($a)
  $log += [SwBuild]::Save($a)
} catch { $log += "ERROR: $_" } finally { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() }
$log | Out-File (Join-Path $PSScriptRoot "fix_revJ_mate_log.txt") -Encoding utf8
$log
