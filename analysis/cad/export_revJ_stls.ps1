# export_revJ_stls.ps1 - one STL per component, in assembly coordinates (mm), for rendering in MATLAB (render_revJ.m).
# Rev J (straight legs) and the rest-pose copy. Read-only; the user's STL export settings are restored afterwards.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$cs = @"
public static class ExS {
  public static string Export(object docO, string file) {
    ModelDoc2 d = (ModelDoc2)docO; SldWorks app = SwTools.App;
    int tOne = (int)swUserPreferenceToggle_e.swSTLComponentsIntoOneFile, tPos = (int)swUserPreferenceToggle_e.swSTLDontTranslateToPositive,
        tBin = (int)swUserPreferenceToggle_e.swSTLBinaryFormat, iUnit = (int)swUserPreferenceIntegerValue_e.swExportStlUnits;
    bool oOne = app.GetUserPreferenceToggle(tOne), oPos = app.GetUserPreferenceToggle(tPos), oBin = app.GetUserPreferenceToggle(tBin);
    int oUnit = app.GetUserPreferenceIntegerValue(iUnit);
    app.SetUserPreferenceToggle(tOne, false); app.SetUserPreferenceToggle(tPos, true); app.SetUserPreferenceToggle(tBin, true);
    app.SetUserPreferenceIntegerValue(iUnit, (int)swLengthUnit_e.swMM);
    int e = 0, w = 0;
    bool ok = d.Extension.SaveAs(file, (int)swSaveAsVersion_e.swSaveAsCurrentVersion,
      (int)swSaveAsOptions_e.swSaveAsOptions_Silent | (int)swSaveAsOptions_e.swSaveAsOptions_Copy, null, ref e, ref w);
    app.SetUserPreferenceToggle(tOne, oOne); app.SetUserPreferenceToggle(tPos, oPos); app.SetUserPreferenceToggle(tBin, oBin);
    app.SetUserPreferenceIntegerValue(iUnit, oUnit);
    return System.IO.Path.GetFileName(file) + (ok ? " ok" : " FAILED " + e);
  }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + $cs) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"; $log = @()
[SwTools]::Connect($false) | Out-Null
try {
  foreach ($p in @(@("walker assy revJ.SLDASM", "stl_revJ"), @("walker assy revJ rest pose.SLDASM", "stl_revJ_rest"))) {
    $dir = Join-Path $PSScriptRoot "renders_revJ\$($p[1])"
    if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }; New-Item -ItemType Directory -Force $dir | Out-Null
    $a = [SwTools]::OpenReadOnly((Join-Path $np $p[0]))
    $log += [ExS]::Export($a, (Join-Path $dir "asm.stl"))
    $log += "  files: " + (Get-ChildItem $dir).Count
    [SwTools]::CloseAll()
  }
} catch { $log += "ERROR: $_" } finally { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() }
$log
