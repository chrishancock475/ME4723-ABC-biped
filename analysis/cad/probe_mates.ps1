# probe_mates.ps1 - read-only: every mate in an assembly with its type, error code and the components / entity types it joins
param([string[]]$Asm = @("walker assy revG.SLDASM", "walker assy revJ.SLDASM"))
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$cs = @"
public static class PM {
  public static string Mates(object docO) {
    ModelDoc2 doc = (ModelDoc2)docO; ((AssemblyDoc)doc).ResolveAllLightWeightComponents(false); doc.ForceRebuild3(false);
    var sb = new System.Text.StringBuilder(); Feature f = (Feature)doc.FirstFeature();
    while (f != null) { if (f.GetTypeName2() == "MateGroup") Walk(f, sb); f = (Feature)f.GetNextFeature(); }
    return sb.ToString();
  }
  static void Walk(Feature p, System.Text.StringBuilder sb) {
    Feature m = (Feature)p.GetFirstSubFeature();
    while (m != null) {
      string t = m.GetTypeName2();
      if (t == "FtrFolder") Walk(m, sb);
      else {
        bool w; int code = m.GetErrorCode2(out w);
        sb.Append("  " + m.Name + " (" + t + ") code " + code + (w ? " warning" : "") + (m.IsSuppressed() ? " SUPPRESSED" : "") + ":");
        Mate2 mt = m.GetSpecificFeature2() as Mate2;
        if (mt != null) for (int i = 0; i < mt.GetMateEntityCount(); i++) {
          MateEntity2 e = mt.MateEntity(i); Component2 c = e.ReferenceComponent;
          double[] pr = (double[])e.EntityParams;
          sb.AppendFormat(" [{0} type {1} params {2}]", c == null ? "?" : c.Name2, e.ReferenceType2,
            pr == null ? "-" : string.Join(",", System.Array.ConvertAll(pr, x => (x * 1000).ToString("F1"))));
        }
        sb.AppendLine();
      }
      m = (Feature)m.GetNextSubFeature();
    }
  }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + $cs) -ReferencedAssemblies $refs
[SwTools]::Connect($false) | Out-Null
$out = @()
try {
  foreach ($f in $Asm) { $d = [SwTools]::OpenReadOnly((Join-Path $PSScriptRoot "new_parts\$f")); $out += "=== $f"; $out += [PM]::Mates($d); [SwTools]::CloseAll() }
} catch { $out += "ERROR: $_" } finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$out | Out-File "$PSScriptRoot\probe_mates_log.txt" -Encoding utf8
$out
