# export_revL_stls.ps1 - one STL per component of "walker assy revL.SLDASM" (2026-12-04, for analysis/make_revL_masses.py: the sim model with every part of rev L; a copy of export_revK_stls.ps1), in assembly
# coordinates (mm), into renders_revL\stl (as export_support_stls.ps1 does for the rev J trial assembly: do the supports clear
# everything in a simulated walk?). As export_revJ_stls.ps1; works in the open SolidWorks without hiding or closing
# anything (the assembly is opened read-only if it is not the active document, and then closed again).
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$exs = [regex]::Match((Get-Content "$PSScriptRoot\export_revJ_stls.ps1" -Raw), '(?s)\$cs = @"\r?\n(.*?)\r?\n"@').Groups[1].Value
if (-not $exs) { throw "class ExS not found in export_revJ_stls.ps1" }
$att = @"
public static class Att2 {
  public static bool Attach() {
    try { SwTools.App = (SldWorks)Marshal.GetActiveObject("SldWorks.Application"); return true; }
    catch { SwTools.Connect(false); return false; }
  }
  // the assembly: the active document if it is that file, otherwise opened read-only (opened = true)
  public static ModelDoc2 Get(string path, out bool opened) {
    ModelDoc2 a = (ModelDoc2)SwTools.App.ActiveDoc; opened = false;
    if (a != null && string.Equals(a.GetPathName(), path, StringComparison.OrdinalIgnoreCase)) return a;
    opened = true; return SwTools.OpenReadOnly(path);
  }
  public static void Close(ModelDoc2 d) { SwTools.App.CloseDoc(d.GetTitle()); }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + $exs + "`n" + $att) -ReferencedAssemblies $refs
$asm = Join-Path $PSScriptRoot "new_parts\walker assy revL.SLDASM"
$dir = Join-Path $PSScriptRoot "renders_revL\stl"
if (-not (Test-Path $asm)) { throw "missing ${asm}: build it first (build_revL.ps1); the last export is left as it is" }
if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }; New-Item -ItemType Directory -Force $dir | Out-Null
$own = -not [Att2]::Attach(); $log = @(); $opened = $false
try {
  $a = [Att2]::Get($asm, [ref]$opened)
  $log += [ExS]::Export($a, (Join-Path $dir "asm.stl"))
  $log += "  files: " + (Get-ChildItem $dir).Count + ", " + ('{0:F1}' -f ((Get-ChildItem $dir | Measure-Object Length -Sum).Sum / 1MB)) + " MB"
  if ($opened -and -not $own) { [Att2]::Close($a) }
} catch { $log += "ERROR: $_" } finally { if ($own) { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() } }
$log
