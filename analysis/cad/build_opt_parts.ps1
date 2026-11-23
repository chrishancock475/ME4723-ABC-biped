# build_opt_parts.ps1 - optimized link copies + simplified kit electronics, SolidWorks hidden.
# Dimensions from optimize_links.m (ABS): mid-span web narrowed to 14 mm with R8 scallops,
# two 1.6 x 8 mm edge ribs on the free face. Team originals are only COPIED, never written.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ((Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
$team = "C:\Users\drago\Documents\capstone 3d printed parts"
$out = Join-Path $PSScriptRoot "new_parts"
function mm([double[]]$v) { ,($v | ForEach-Object { $_ / 1000.0 }) }
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  if ($false) {
  # ---------- thigh (knee at z = 0, hip at z = 100; outer face is y = 0, ribs go -y) ----------
  $dst = Join-Path $out "thigh linkage opt.SLDPRT"
  Copy-Item "$team\thigh linkage.SLDPRT" $dst -Force
  $d = [SwTools]::OpenEditable($dst)
  $log += "THIGH before: " + [SwBuild]::Report($d)
  $log += [SwBuild]::SlotCutsTop($d, (mm @(15,38,15,74,16,  -15,38,-15,74,16)), "Opt scallops")
  $log += [SwBuild]::RectsTop($d, (mm @(5.4,32,7,95,  -7,32,-5.4,95)), 0.008, $true, "Opt ribs")
  $log += [SwBuild]::SetAbs($d)
  $log += "THIGH after:  " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $out, "thigh_opt")
  $log += [SwTools]::ExportStl($d, (Join-Path $out "thigh_opt.stl"))
  [SwBuild]::Close($d)

  # ---------- shin + foot ch4 (from ch3; sole z = 0, knee z = 100; inner face y = 0, ribs go -y) ----------
  $dst = Join-Path $out "shin and foot ch4 opt.SLDPRT"
  Copy-Item (Join-Path $out "shin and foot linkage ch3 rocker tab.SLDPRT") $dst -Force
  $d = [SwTools]::OpenEditable($dst)
  $log += "SHIN before: " + [SwBuild]::Report($d)
  $log += [SwBuild]::SlotCutsTop($d, (mm @(15,42,15,70,16,  -15,42,-15,70,16)), "Opt scallops")
  $log += [SwBuild]::RectsTop($d, (mm @(5.4,20,7,78,  -7,20,-5.4,78)), 0.008, $true, "Opt ribs")
  $log += [SwBuild]::SetAbs($d)
  $log += "SHIN after:  " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $out, "shin_ch4_opt")
  $log += [SwTools]::ExportStl($d, (Join-Path $out "shin_ch4_opt.stl"))
  [SwBuild]::Close($d)

  }
  # ---------- Nano Motor Carrier (simplified): 80 x 50 x 1.6 board, Nano headers hanging below ----------
  $p = Join-Path $out "kit Nano Motor Carrier (simplified).SLDPRT"; $log += [SwBuild]::NewPartFile($p); $d = [SwTools]::OpenEditable($p)
  $log += [SwBuild]::RectsTop($d, (mm @(-40,-25,40,25)), 0.0016, $false, "Board")
  $log += [SwBuild]::RectsTop($d, (mm @(-19,6.37,19,8.87,  -19,-8.87,19,-6.37)), 0.0085, $true, "Nano headers")
  $log += "CARRIER: " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportStl($d, (Join-Path $out "kit_motor_carrier.stl"))
  [SwBuild]::Close($d)

  # ---------- Arduino Nano 33 IoT (simplified): 45 x 18 x 1.6 board + module below ----------
  $p = Join-Path $out "kit Nano 33 IoT (simplified).SLDPRT"; $log += [SwBuild]::NewPartFile($p); $d = [SwTools]::OpenEditable($p)
  $log += [SwBuild]::RectsTop($d, (mm @(-22.5,-9,22.5,9)), 0.0016, $false, "Board")
  $log += [SwBuild]::RectsTop($d, (mm @(-6,-7,8,7)), 0.002, $true, "Module")
  $log += "NANO: " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportStl($d, (Join-Path $out "kit_nano33iot.stl"))
  [SwBuild]::Close($d)

  # ---------- kit 18650 cell in holder (simplified) ----------
  $p = Join-Path $out "kit 18650 in holder (simplified).SLDPRT"; $log += [SwBuild]::NewPartFile($p); $d = [SwTools]::OpenEditable($p)
  $log += [SwBuild]::RectsTop($d, (mm @(-33,-10.5,33,10.5)), 0.009, $false, "Holder")
  $log += [SwBuild]::CylinderX($d, 0.0107, 0, 0.0092, 0.065, "18650 cell")
  $log += "BATTERY: " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportStl($d, (Join-Path $out "kit_18650.stl"))
  [SwBuild]::Close($d)
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $PSScriptRoot "build_opt_parts_log.txt")


