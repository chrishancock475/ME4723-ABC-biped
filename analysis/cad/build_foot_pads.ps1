# build_foot_pads.ps1 - TPU grip pads for the rocker feet, OUTSIDE the assembly (the feet in the assemblies are untouched).
#  1. "shin and foot ch5 pad grooves.SLDPRT": a copy of the ch5 shin/foot with three dovetail grooves cut across the sole
#     (fore-aft positions x = -25, 0, +25 mm). Each groove runs sideways from the outer edge of the foot (open) to
#     0.5 mm short of where the tab starts (closed end = the pad's stop). Groove: 4.0 mm wide at the sole, 6.0 mm at
#     2.0 mm depth (dovetail), cut radially into the 200 mm rocker arc.
#  2. "TPU foot pad.SLDPRT": a FLAT 1.6 mm pad (prints flat, outer face on the bed) that bends onto the rocker.
#     Body section 88.7 mm (arc length of the sole from x = -44 to +44) x 23.5 mm, tab section 40.1 x 51 mm, three
#     dovetail rails 1.8 mm tall: 3.7 mm wide at the pad, 5.5 mm at the top = 0.15 mm glue gap per side, 0.2 mm on top.
#     The rails slide in from the outer edge; the closed groove ends stop them with a 0.5 mm glue gap.
# -Light: build only the light pad (0.8 mm, sole section only, same rails; the tab stays bare ABS).
param([switch]$Light)
# Part frame of the shin: x fore-aft, y lateral (tab at -y), z up the leg; sole arc centre (x 0, z 200), R 200.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
$dir = Join-Path $PSScriptRoot "foot_pads"; New-Item -ItemType Directory -Force $dir | Out-Null
$stlDir = Join-Path (Split-Path (Split-Path $PSScriptRoot)) "STL for printing\foot_pads"; New-Item -ItemType Directory -Force $stlDir | Out-Null
$src = Join-Path $PSScriptRoot "new_parts\shin and foot ch5 opt fillets.SLDPRT"
$foot = Join-Path $dir "shin and foot ch5 pad grooves.SLDPRT"
$pad = Join-Path $dir "TPU foot pad.SLDPRT"; if ($Light) { $pad = Join-Path $dir "TPU foot pad light (sole only).SLDPRT" }
$R = 200.0
# --- geometry (mm) ---
$w0 = 4.0; $w1 = 6.0; $gd = 2.0          # groove: width at sole, width at depth, depth
$c = 0.15; $ct = 0.2                     # glue gap per side, glue gap on top
$tP = 1.6                                # pad thickness
if ($Light) { $tP = 0.8 }
$xs = @(-25.0, 0.0, 25.0)                # groove positions along the sole (x)
$gyLo = -9.5; $gyHi = 16.0               # groove from 0.5 mm short of the tab (y = -10) out through the outer edge (y = 15)
function sk([double[]]$xz) { $o = @(); for ($i = 0; $i -lt $xz.Count; $i += 2) { $o += $xz[$i] / 1000; $o += -$xz[$i + 1] / 1000 }; ,[double[]]$o }   # (x, z) mm -> Top Plane sketch (x, -z) m
function groove([double]$xc) {
  $th = [math]::Asin($xc / $R); $Ax = $R * [math]::Sin($th); $Az = $R - $R * [math]::Cos($th)
  $tx = [math]::Cos($th); $tz = [math]::Sin($th); $nx = -[math]::Sin($th); $nz = [math]::Cos($th)   # tangent, inward normal
  $a = $w0/2; $b = $w1/2
  $pts = @(@((-$a), -1.0), @($a, -1.0), @($a, 0.0), @($b, $gd), @((-$b), $gd), @((-$a), 0.0))
  $xz = @(); foreach ($p in $pts) { $xz += $Ax + $p[0]*$tx + $p[1]*$nx; $xz += $Az + $p[0]*$tz + $p[1]*$nz }
  sk $xz
}
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  # ---------- 1. grooved copy of the foot ----------
  if (-not $Light) {
  Copy-Item $src $foot -Force
  $d = [SwTools]::OpenEditable($foot)
  $log += "FOOT before: " + [SwBuild]::Report($d)
  $k = 0; foreach ($x in $xs) { $k++; $log += [SwBuild]::PolyCutY($d, (groove $x), $gyLo / 1000, $gyHi / 1000, "Pad groove $k (x $x)") }
  $log += "FOOT after:  " + [SwBuild]::Report($d)
  $log += [SwBuild]::Save($d)
  $log += [SwTools]::ExportViews($d, $dir, "foot_grooves")
  $log += [SwTools]::ExportStl($d, (Join-Path $dir "foot_grooves.stl"))
  [SwBuild]::Close($d)
  }
  # ---------- 2. flat TPU pad ----------
  $sB = $R * [math]::Asin(44.0 / $R); $sT = $R * [math]::Asin(20.0 / $R)      # arc lengths of the sole (+-44) and tab (+-20) sections
  $rb = $w0 - 2*$c; $rt = ($w0 + ($w1 - $w0) * ($gd - $ct) / $gd) - 2*$c; $rh = $gd - $ct   # rail base width, top width, height
  $poly = @(-$sB, 0, $sB, 0, $sB, $tP)
  foreach ($x in ($xs | Sort-Object -Descending)) { $s = $R * [math]::Asin($x / $R); $poly += @(($s + $rb/2), $tP, ($s + $rt/2), ($tP + $rh), ($s - $rt/2), ($tP + $rh), ($s - $rb/2), $tP) }
  $poly += @(-$sB, $tP)
  $log += [SwBuild]::NewPartFile($pad)
  $p = [SwTools]::OpenEditable($pad)
  $log += [SwBuild]::PolyExtrudeM($p, (sk $poly), -0.009, 0.0145, "Pad body + rails", $false)
  if (-not $Light) { $log += [SwBuild]::PolyExtrudeM($p, (sk @(-$sT, 0, $sT, 0, $sT, $tP, -$sT, $tP)), -0.060, -0.009, "Pad tab section", $true) }
  $log += "PAD: " + [SwBuild]::Report($p)
  $log += [SwBuild]::Save($p)
  $nm = if ($Light) { "tpu_pad_light" } else { "tpu_pad" }
  $log += [SwTools]::ExportViews($p, $dir, $nm)
  $log += [SwTools]::ExportStl($p, (Join-Path $dir "$nm.stl"))
  [SwBuild]::Close($p)
  if (-not $Light) { $log += [SwTools]::ExportStlFine($foot, (Join-Path $stlDir "shin and foot ch5 pad grooves - ABS (print 2).stl")) }
  $stlName = if ($Light) { "TPU foot pad light sole only - TPU 95A (print 2).stl" } else { "TPU foot pad - TPU 95A (print 2).stl" }
  $log += [SwTools]::ExportStlFine($pad, (Join-Path $stlDir $stlName))
  $log += ("rail sizes: base {0:F2} / top {1:F2} / height {2:F2} mm" -f $rb, $rt, $rh)
  # ("rail: base {0:F2} mm, top {1:F2} mm, height {2:F2} mm; groove: {3} -> {4} mm wide, {5} mm deep; pad sections {6:F1} and {7:F1} mm long" -f $rb, $rt, $rh, $w0, $w1, $gd, 2*$sB, 2*$sT)
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath (Join-Path $dir "build_foot_pads_log.txt")
