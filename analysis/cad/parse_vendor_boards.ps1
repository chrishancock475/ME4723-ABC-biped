# parse_vendor_boards.ps1 - turn Arduino's official board files into simple 3D build data (JSON, mm).
#  Nano Motor Carrier (Altium .PcbDoc): board outline + every component 3D body (plan polygon, standoff,
#    overall height, top/bottom side) + the two Nano socket positions.
#  Nano 33 IoT (Eagle .brd): board outline, holes, components as boxes sized from their IPC package names.
# The files are only read as data.
$root = Split-Path (Split-Path $PSScriptRoot)
$out = Join-Path $PSScriptRoot "vendor_boards.json"
$mil = 0.0254
function num($s) { [double]::Parse(($s -replace 'mil', '').Trim(), [Globalization.CultureInfo]::InvariantCulture) }

# ---------------- Motor Carrier (Altium) ----------------
$pcb = Get-ChildItem (Join-Path $root "vendor CAD\Nano Motor Carrier ABX00041\extracted") -Recurse -Filter *.PcbDoc | Select-Object -First 1
$b = [IO.File]::ReadAllBytes($pcb.FullName)
$t = [Text.Encoding]::GetEncoding(28591).GetString($b)
function props($s) { $h = @{}; foreach ($m in [regex]::Matches($s, '\|?([A-Z0-9_.]+)=([^|]*)')) { if (-not $h.ContainsKey($m.Groups[1].Value)) { $h[$m.Groups[1].Value] = $m.Groups[2].Value } }; $h }
$bodies = @()
foreach ($m in [regex]::Matches($t, '\|OVERALLHEIGHT=')) {
  $s = $t.LastIndexOf('V7_LAYER=', $m.Index); $e = $t.IndexOf([char]0, $m.Index)
  if ($s -lt 0 -or $e -lt 0) { continue }
  $p = props ($t.Substring($s, $e - $s))
  $n = [BitConverter]::ToUInt32($b, $e + 1)
  if ($n -lt 3 -or $n -gt 400) { continue }
  $pts = @()
  for ($i = 0; $i -lt $n; $i++) {
    $o = $e + 5 + 16 * $i
    $pts += , @([math]::Round([BitConverter]::ToDouble($b, $o) / 1e4 * $mil, 4), [math]::Round([BitConverter]::ToDouble($b, $o + 8) / 1e4 * $mil, 4))
  }
  $bodies += [pscustomobject]@{ side = [int]$p['BODYPROJECTION']; z0 = (num $p['STANDOFFHEIGHT']) * $mil; z1 = (num $p['OVERALLHEIGHT']) * $mil; pts = $pts; model = $p['MODEL.NAME'] }
}
# components (designator, pattern, position)
$comps = @()
foreach ($m in [regex]::Matches($t, '\|SELECTION=[^\x00]*?\|SOURCEDESIGNATOR=[^|\x00]*')) {
  $p = props $m.Value
  if ($p.ContainsKey('X') -and $p.ContainsKey('PATTERN')) {
    $comps += [pscustomobject]@{ des = $p['SOURCEDESIGNATOR']; pattern = $p['PATTERN']; layer = $p['LAYER']; x = (num $p['X']) * $mil; y = (num $p['Y']) * $mil; rot = [double]::Parse($p['ROTATION'].Trim(), [Globalization.CultureInfo]::InvariantCulture) }
  }
}
# board outline: the Board record that carries VX/VY vertices
# (the first VX/VY vertex list in the file is the board edge; arc vertices (KIND=1) are sampled)
$outline = @()
$m0 = [regex]::Match($t, '\|VX0=')
$p = props ($t.Substring($m0.Index, $t.IndexOf([char]0, $m0.Index) - $m0.Index))
$k = 0
while ($p.ContainsKey("VX$k")) {
  $kind = 0; if ($p.ContainsKey("KIND$k")) { $kind = [int]$p["KIND$k"] }
  if ($kind -eq 1) {
    $cx = num $p["CX$k"]; $cy = num $p["CY$k"]; $r = num $p["R$k"]
    $sa = [double]::Parse($p["SA$k"].Trim(), [Globalization.CultureInfo]::InvariantCulture)
    $ea = [double]::Parse($p["EA$k"].Trim(), [Globalization.CultureInfo]::InvariantCulture)
    if ($ea -lt $sa) { $ea += 360 }
    # walk the arc in the direction that starts nearest this vertex
    $vx = num $p["VX$k"]; $vy = num $p["VY$k"]
    $ds = [math]::Abs($vx - ($cx + $r * [math]::Cos($sa * [math]::PI / 180))) + [math]::Abs($vy - ($cy + $r * [math]::Sin($sa * [math]::PI / 180)))
    $de = [math]::Abs($vx - ($cx + $r * [math]::Cos($ea * [math]::PI / 180))) + [math]::Abs($vy - ($cy + $r * [math]::Sin($ea * [math]::PI / 180)))
    $angs = 0..6 | ForEach-Object { $sa + ($ea - $sa) * $_ / 6 }
    if ($de -lt $ds) { [array]::Reverse($angs) }
    foreach ($a in $angs) { $outline += , @([math]::Round(($cx + $r * [math]::Cos($a * [math]::PI / 180)) * $mil, 4), [math]::Round(($cy + $r * [math]::Sin($a * [math]::PI / 180)) * $mil, 4)) }
  } else {
    $outline += , @([math]::Round((num $p["VX$k"]) * $mil, 4), [math]::Round((num $p["VY$k"]) * $mil, 4))
  }
  $k++
}
$carrier = [pscustomobject]@{ outline = $outline; bodies = $bodies; components = $comps }

# ---------------- Nano 33 IoT (Eagle) ----------------
$brd = Get-ChildItem (Join-Path $root "vendor CAD\Nano 33 IoT ABX00027\extracted") -Recurse -Filter *.brd | Select-Object -First 1
[xml]$x = Get-Content $brd.FullName -Raw
$known = @{   # package -> L, W, H (mm), from the part datasheets
  'NINA-W1X' = @(14.0, 10.0, 3.8); 'ZX62-AB-5PA' = @(7.5, 5.6, 2.7); 'C&K_PTS820_NO_HOLES' = @(4.2, 3.2, 2.5)
  'MPM3610' = @(5.0, 3.0, 1.6); 'LGA14L' = @(3.0, 2.5, 0.86); 'U.FL-R-SMT-1(60)/NO_CREAM' = @(3.0, 2.6, 1.25)
}
$boxes = @()
foreach ($el in $x.eagle.drawing.board.elements.element) {
  $pk = $el.package; $rot = "$($el.rot)"
  if ($rot.StartsWith('M')) { continue }                     # bottom side parts are tiny; skip
  $d = $null
  if ($known.ContainsKey($pk)) { $d = $known[$pk] }
  elseif ($pk -match '(\d{3,4})X(\d{3,4})X(\d{2,3})') { $d = @(([double]$Matches[1] / 100), ([double]$Matches[2] / 100), ([double]$Matches[3] / 100)) }
  elseif ($pk -match '^(\d\d)(\d\d)-?\D*(\d\d)(\d\d)X(\d\d)') { $d = @(([double]$Matches[3] / 10), ([double]$Matches[4] / 10), ([double]$Matches[5] / 100)) }
  if ($d -eq $null) { continue }
  $a = 0; if ($rot -match 'R(\d+)') { $a = [int]$Matches[1] }
  $L = $d[0]; $W = $d[1]; if ($a -eq 90 -or $a -eq 270) { $L = $d[1]; $W = $d[0] }
  $boxes += [pscustomobject]@{ name = $el.name; x = [double]$el.x; y = [double]$el.y; L = $L; W = $W; H = $d[2] }
}
$nano = [pscustomobject]@{ outline = @(@(0, 0), @(44, 0), @(44, 17.78), @(0, 17.78)); holes = @(@(1.27, 1.27), @(1.27, 16.51), @(41.91, 1.27), @(41.91, 16.51)); holeD = 1.651; headerRowsY = @(1.27, 16.51); headerX = @(3.81, 39.37); boxes = $boxes }

[pscustomobject]@{ carrier = $carrier; nano = $nano } | ConvertTo-Json -Depth 6 -Compress | Set-Content $out -Encoding UTF8
"carrier: outline $($outline.Count) vertices, $($bodies.Count) bodies, $($comps.Count) components"
$ox = $outline | % { $_[0] }; $oy = $outline | % { $_[1] }
"carrier outline extents: x {0:F2}..{1:F2}  y {2:F2}..{3:F2} mm" -f ($ox | Measure -Min).Minimum, ($ox | Measure -Max).Maximum, ($oy | Measure -Min).Minimum, ($oy | Measure -Max).Maximum
"bodies: top $(@($bodies | ? side -eq 0).Count), bottom $(@($bodies | ? side -eq 1).Count); tallest {0:F1} mm" -f (($bodies | % z1) | Measure -Max).Maximum
"connectors/tall parts:"; $comps | ? { $_.des -match '^J|^U|^BAT|^SW' } | % { "  {0,-12} {1,-28} ({2:F1}, {3:F1}) rot {4} {5}" -f $_.des, $_.pattern, $_.x, $_.y, $_.rot, $_.layer }
"nano: $($boxes.Count) component boxes"
