# delete_stray_servo.ps1 - delete the stray "ServoMotor 2-4" (about 0.9 m from the robot, previously only
# suppressed) from this project's assembly copies. The team folder is never opened for writing.
# -ListOnly just reports the components.
param([switch]$ListOnly, [string]$name = "ServoMotor 2-4")
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
Add-Type -ReferencedAssemblies $refs -TypeDefinition @"
using System; using System.Text; using SolidWorks.Interop.sldworks;
public static class StrayTools {
  public static string List(ModelDoc2 doc) {
    var sb = new StringBuilder();
    foreach (object o in (object[])((AssemblyDoc)doc).GetComponents(true)) {
      Component2 c = (Component2)o;
      double[] t = c.Transform2 == null ? null : (double[])c.Transform2.ArrayData;
      string pos = t == null ? "" : String.Format(" at ({0:F0}, {1:F0}, {2:F0}) mm", t[9]*1000, t[10]*1000, t[11]*1000);
      sb.AppendLine("  " + c.Name2 + (c.IsSuppressed() ? " [suppressed]" : "") + pos + "  <" + System.IO.Path.GetFileName(c.GetPathName()) + ">");
    }
    return sb.ToString();
  }
  public static string Delete(ModelDoc2 doc, string comp) {
    string title = System.IO.Path.GetFileNameWithoutExtension(doc.GetPathName());
    doc.ClearSelection2(true);
    if (!doc.Extension.SelectByID2(comp + "@" + title, "COMPONENT", 0, 0, 0, false, 0, null, 0)) return "select " + comp + " FAILED (not in assembly?)";
    bool ok = doc.Extension.DeleteSelection2(0);
    doc.ForceRebuild3(false);
    return "deleted " + comp + ": " + ok;
  }
}
"@
$team = "C:\Users\drago\Documents\capstone 3d printed parts"
$before = Get-ChildItem $team -Recurse -File | Sort-Object LastWriteTime -Descending | Select-Object -First 1
$asms = @((Join-Path $PSScriptRoot "new_parts\walker assy opt ABS.SLDASM"), (Join-Path $PSScriptRoot "4dof\walker assy 4dof.SLDASM"))
$bak = Join-Path $PSScriptRoot "backup_before_stray_delete"
if (-not $ListOnly) { New-Item -ItemType Directory -Force $bak | Out-Null; foreach ($a in $asms) { Copy-Item $a $bak -Force } }
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  foreach ($p in $asms) {
    $log += "=== $p"
    $d = [SwTools]::OpenEditable($p)
    $log += "before:"; $log += [StrayTools]::List($d)
    if (-not $ListOnly) {
      $log += [StrayTools]::Delete($d, $name)
      $log += [SwBuild]::MateErrors($d)
      $log += "after:"; $log += [StrayTools]::List($d)
      $log += [SwBuild]::Save($d)
    }
    [SwTools]::CloseAll()
  }
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$after = Get-ChildItem $team -Recurse -File | Sort-Object LastWriteTime -Descending | Select-Object -First 1
$log += "team folder newest file before: $($before.Name) $($before.LastWriteTime); after: $($after.Name) $($after.LastWriteTime)"
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "delete_stray_servo_log.txt")
