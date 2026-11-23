# build_rocker_tab.ps1 - makes "shin and foot linkage ch3 rocker tab.SLDPRT" from a COPY of the team's
# "shin and foot linkage ch2.SLDPRT" (the original is never opened for writing).
# Tab: 42 mm long (sole arc -21..+21 mm), 4 mm thick, underside on the 200 mm sole radius,
# from the sole's inner edge (local y = -10) to 20 mm past the body midline (local y = -60.95).
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) -ReferencedAssemblies $refs
$src = "C:\Users\drago\Documents\capstone 3d printed parts\shin and foot linkage ch2.SLDPRT"
$outDir = Join-Path $PSScriptRoot "new_parts"; New-Item -ItemType Directory -Force $outDir | Out-Null
$final = Join-Path $outDir "shin and foot linkage ch3 rocker tab.SLDPRT"
$trial = Join-Path $outDir "_trial.SLDPRT"
$R = 0.200; $half = 0.021; $thk = 0.004; $depth = 0.06095
[SwTools]::Connect($true)
try {
  $done = $false
  foreach ($zs in 1.0, -1.0) { foreach ($dir in $false, $true) {
    if ($done) { continue }
    Copy-Item $src $trial -Force
    $res = [SwTools]::AddRockerTab($trial, $R, $half, $thk, $depth, $zs, $dir, $false)
    "zSign $zs dir $dir -> $res"
    # expected: box min y = -60.95, min z = 0.0 (tab sits at the sole), max z unchanged = 120.0
    if ($res -match 'min \(([-\d\.]+),([-\d\.]+),([-\d\.]+)\) max \(([-\d\.]+),([-\d\.]+),([-\d\.]+)\)') {
      $ymin = [double]$Matches[2]; $zmin = [double]$Matches[3]; $zmax = [double]$Matches[6]
      if ([Math]::Abs($ymin + 60.95) -lt 0.2 -and [Math]::Abs($zmin) -lt 0.2 -and [Math]::Abs($zmax - 120) -lt 0.2) {
        Copy-Item $src $final -Force
        "FINAL: " + [SwTools]::AddRockerTab($final, $R, $half, $thk, $depth, $zs, $dir, $true)
        $done = $true
      }
    }
  } }
  if (-not $done) { "No orientation matched - nothing saved." }
  Remove-Item $trial -ErrorAction SilentlyContinue
  if ($done) {
    "--- inspection of the new part:"
    [SwTools]::Inspect($final, $false)
    [SwTools]::ExportPart($final, $outDir, "shin_foot_ch3_rocker_tab", $true)
  }
} finally { [SwTools]::CloseAll(); [SwTools]::Quit() }

