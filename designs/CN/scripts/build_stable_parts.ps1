# build_stable_parts.ps1 - NEW parts for the stable CN design (all in designs\CN\cad_copy; CN's originals untouched)
#   CN rocker tab foot.SLDPRT : rocker sole R 243.7 mm, 2 x 55 mm arc, 5 mm thick, 24.6 mm wide; 3.5 mm inward tab over
#                               +/-21 mm reaching 20 mm past the midline; socket for the shin bar plug; 2 gussets; 3.2 mm cross pin
#                               frame: origin = sole lowest point, X forward, Y outward (leg on +x), Z up the shin
#   CN shin bar stable.SLDPRT : knee eye (r 7.4, 4.4 wide to fit the 4.8 mm fork slot, 3.1 mm hole); bar 11.5 (lateral) x 6 (fore-aft) mm;
#                               12.4 mm square plug for the foot socket; 3.2 mm cross pin hole
#                               frame: origin = knee axle, X outward (lateral), Y down the shin, Z backward
#   Thigh stable.SLDPRT       : copy of CN's Thigh.SLDPRT + 3 x 3.3 mm rib under the lower strap (s = 40..84 mm)
param([double]$ts = 0.005, [double]$tt = 0.0035, [double]$shinT = 0.0115, [double]$shinB = 0.006)
$root = "C:\Users\drago\Documents\ME4723 Biped Analysis"; $cp = "$root\designs\CN\cad_copy"
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
$cs = (Get-Content "$root\analysis\cad\SwTools.cs" -Raw) + "`n" + ((Get-Content "$root\analysis\cad\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '') + "`n" + ((Get-Content "$PSScriptRoot\SwCNBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')
Add-Type -TypeDefinition $cs -ReferencedAssemblies $refs
$R = 0.2437; $half = 0.055; $tabT = 0.021; $legX = 0.0459; $over = 0.020; $wF = 0.0123
function ArcPoly([double]$a, [double]$t, [int]$n) {   # rocker segment |arc| <= a, thickness t, as Top Plane sketch coords (x, -z)
  $p = New-Object System.Collections.Generic.List[double]
  for ($i = 0; $i -le $n; $i++) { $f = (-$a + 2*$a*$i/$n)/$R; $p.Add($R*[Math]::Sin($f)); $p.Add(-($R - $R*[Math]::Cos($f))) }
  for ($i = $n; $i -ge 0; $i--) { $f = (-$a + 2*$a*$i/$n)/$R; $p.Add(($R-$t)*[Math]::Sin($f)); $p.Add(-($R - ($R-$t)*[Math]::Cos($f))) }
  return ,$p.ToArray()
}
function Rect([double]$x0, [double]$z0, [double]$x1, [double]$z1) { return ,[double[]]($x0, -$z0, $x1, -$z0, $x1, -$z1, $x0, -$z1) }
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  # ---------- rocker tab foot ----------
  $f = "$cp\CN rocker tab foot.SLDPRT"; if (Test-Path $f) { Remove-Item $f }
  $log += [SwBuild]::NewPartFile($f); $d = [SwTools]::OpenEditable($f)
  $log += [SwBuild]::PolyExtrude($d, (ArcPoly $half $ts 40), -$wF, $wF, "Rocker sole")
  $log += [SwBuild]::PolyExtrude($d, (ArcPoly $tabT $tt 16), -($wF - 0.0003), -($legX + $over), "Rocker tab")
  $si = 0.0064; $wh = 0.0025; $zt = 0.032; $zb = 0.003
  $log += [SwBuild]::PolyExtrude($d, (Rect $si $zb ($si+$wh) $zt), -($si+$wh), ($si+$wh), "Socket front")
  $log += [SwBuild]::PolyExtrude($d, (Rect (-$si-$wh) $zb (-$si) $zt), -($si+$wh), ($si+$wh), "Socket back")
  $log += [SwBuild]::PolyExtrude($d, (Rect (-$si) $zb $si $zt), $si, ($si+$wh), "Socket outer wall")
  $log += [SwBuild]::PolyExtrude($d, (Rect (-$si) $zb $si $zt), -$si, -($si+$wh), "Socket inner wall")
  $log += [SwBuild]::PolyExtrude($d, (Rect (-$si) $zb $si 0.0094), -$si, $si, "Socket floor")
  $log += [SwBuild]::PolyExtrude($d, [double[]](0.0085, -0.030, 0.0085, -0.004, 0.045, -0.0085), -0.0015, 0.0015, "Front gusset")
  $log += [SwBuild]::PolyExtrude($d, [double[]](-0.0085, -0.030, -0.045, -0.0085, -0.0085, -0.004), -0.0015, 0.0015, "Back gusset")
  # tab rib: 3 mm wide x 6 mm tall along the top of the tab, from the socket out to 45 mm (FEA: tab tip flex 1.84 mm without it)
  $log += [SwBuild]::PolyExtrude($d, (Rect -0.0015 0.003 0.0015 0.009), -0.0064, -0.045, "Tab rib")
  $log += [SwBuild]::HolesThrough($d, [double[]](0, -0.0204, 0.0032), "Cross pin hole")
  $log += [SwBuild]::SetAbs($d)
  $log += "FOOT: " + [SwCNBuild]::PartReport($d)
  $log += [SwBuild]::Save($d); [SwTools]::CloseAll()
  # ---------- shin bar ----------
  $f = "$cp\CN shin bar stable.SLDPRT"; if (Test-Path $f) { Remove-Item $f }
  $log += [SwBuild]::NewPartFile($f); $d = [SwTools]::OpenEditable($f)
  $log += [SwBuild]::CylinderX($d, 0, 0, 0.0074, 0.0044, "Knee eye")
  $log += [SwBuild]::PolyExtrude($d, (Rect -0.0022 -0.005 0.0022 0.005), 0.005, 0.0125, "Eye stub")
  $log += [SwBuild]::PolyExtrude($d, (Rect (-$shinT/2) (-$shinB/2) ($shinT/2) ($shinB/2)), 0.012, 0.122, "Bar")
  $log += [SwBuild]::PolyExtrude($d, (Rect -0.0062 -0.0062 0.0062 0.0062), 0.1217, 0.142, "Foot plug")
  $log += [SwCNBuild]::CutCylinderX($d, 0, 0, 0.00155, "Knee axle hole")
  $log += [SwCNBuild]::CutCylinderX($d, 0.131, 0, 0.0016, "Cross pin hole")
  $log += [SwBuild]::SetAbs($d)
  $log += "SHIN: " + [SwCNBuild]::PartReport($d)
  $log += [SwBuild]::Save($d); [SwTools]::CloseAll()
  # ---------- thigh copy + strap rib ----------
  $f = "$cp\Thigh stable.SLDPRT"; Copy-Item "$cp\Thigh.SLDPRT" $f -Force; (Get-Item $f).IsReadOnly = $false
  $rc = Get-Content "$PSScriptRoot\rib_coords.txt"; $xy = [double[]]($rc[0].TrimEnd(',').Split(',')); $y0 = [double]$rc[1]; $y1 = [double]$rc[2]
  $d = [SwTools]::OpenEditable($f)
  $log += "THIGH before: " + [SwCNBuild]::PartReport($d)
  $log += [SwBuild]::PolyExtrude($d, $xy, $y0, $y1, "Strap rib")
  $log += "THIGH after: " + [SwCNBuild]::PartReport($d)
  $log += [SwBuild]::Save($d); [SwTools]::CloseAll()
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$log | Tee-Object -FilePath "$cp\build_stable_parts_log.txt"

