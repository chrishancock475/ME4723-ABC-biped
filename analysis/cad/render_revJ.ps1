# render_revJ.ps1 - pictures of the full-hardware assembly: whole robot (standing straight and rest pose) and close-ups of
# the joints and the board screws. Reference geometry hidden so zoom-to-fit frames the robot. Read-only (files not saved).
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$cs = @"
public static class Rnd {
  public static string Shot(object docO, string view, double[] box, string file) {
    ModelDoc2 d = (ModelDoc2)docO;
    d.Extension.SetUserPreferenceToggle((int)swUserPreferenceToggle_e.swViewDisplayHideAllTypes, 0, true);
    d.ShowNamedView2(view, -1);
    if (box == null) d.ViewZoomtofit2(); else d.ViewZoomTo2(box[0] / 1000, box[1] / 1000, box[2] / 1000, box[3] / 1000, box[4] / 1000, box[5] / 1000);
    d.GraphicsRedraw2();
    int e = 0, w = 0;
    bool ok = d.Extension.SaveAs(file, (int)swSaveAsVersion_e.swSaveAsCurrentVersion,
      (int)swSaveAsOptions_e.swSaveAsOptions_Silent | (int)swSaveAsOptions_e.swSaveAsOptions_Copy, null, ref e, ref w);
    return System.IO.Path.GetFileName(file) + (ok ? " ok" : " FAILED " + e);
  }
}
"@
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + $cs) -ReferencedAssemblies $refs
$np = Join-Path $PSScriptRoot "new_parts"; $out = Join-Path $PSScriptRoot "renders_revJ"; New-Item -ItemType Directory -Force $out | Out-Null
$log = @("render_revJ $(Get-Date -Format s)")
[SwTools]::Connect($false) | Out-Null
try {
  $a = [SwTools]::OpenReadOnly((Join-Path $np "walker assy revJ.SLDASM"))
  $shots = @(
    @("*Isometric", $null, "revJ_isometric.png"),
    @("*Front", $null, "revJ_front.png"),
    @("*Right", $null, "revJ_side.png"),
    @("*Isometric", [double[]]@(612, 880, 1270, 660, 940, 1335), "revJ_left_hip_joint.png"),       # horn, horn screws/nuts, hip tab screws
    @("*Isometric", [double[]]@(600, 780, 1275, 665, 845, 1330), "revJ_left_knee_joint.png"),      # knee horn, tab screws/nuts
    @("*Top", [double[]]@(642, 860, 1272, 734, 925, 1335), "revJ_boards_top.png"),                 # carrier screws
    @("*Bottom", [double[]]@(642, 840, 1272, 734, 875, 1335), "revJ_chassis_bottom_nuts.png")      # carrier nuts, bracket
  )
  foreach ($s in $shots) { $log += [Rnd]::Shot($a, $s[0], $s[1], (Join-Path $out $s[2])) }
  [SwTools]::CloseAll()
  $r = [SwTools]::OpenReadOnly((Join-Path $np "walker assy revJ rest pose.SLDASM"))
  foreach ($s in @(@("*Right", "revJ_rest_pose_side.png"), @("*Front", "revJ_rest_pose_front.png"), @("*Isometric", "revJ_rest_pose_isometric.png"))) {
    $log += [Rnd]::Shot($r, $s[0], $null, (Join-Path $out $s[1]))
  }
} catch { $log += "ERROR: $_" } finally { try { [SwTools]::CloseAll() } catch {}; [SwTools]::Quit() }
$log | Out-File (Join-Path $PSScriptRoot "render_revJ_log.txt") -Encoding utf8
$log
