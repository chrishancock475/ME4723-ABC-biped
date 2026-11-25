# smv_run.ps1 - run one test of the suspended motion validation (docs/SPEC_suspended_motion_validation.md) over USB.
#
#   & ".\smv_run.ps1" -Test t5 -Port COM7 -Leg L -Forward right [-Camera 1] [-Watchdog] [-Show]
#
# Tests (spec section 6):  sync  t4 (rest hold 60 s)  t5 (joint direction / steps)  t6 (E-STOP timing)
#   t7 (unlock glide + rest glide, covers T9)  t8 (gait, balance off; -Cycles 6)  t11 (gait, balance on; -Cycles 3)
#   t12 (endurance: t8 with -Cycles 90)  monitor (log + film only, sends nothing but t; use it for T2 and for T10 with
#   MATLAB air_walk('keepalive'))
#
# What it does: opens the port, turns USB telemetry on and logs every line with the PC time (unix ms), starts
# track_joints.py to film the near leg, does a sync wiggle of the near hip, runs the test, puts the robot back in the
# rest pose LOCKED, then analyses: track_joints.py analyse + compare_smv.py. Files: logs_cam\smv_<test>_<leg>_<time>*
#
# SAFETY: ANY KEY in this console = E-STOP (sends x: servos limp, LOCKED). So does the watchdog (-Watchdog) and a
# battery below -MinV. Commands sent over USB are not covered by the robot's keep-alive lock, so keep this window in
# front and a hand on the keyboard; the PC app's E-STOP over Bluetooth also still works.
# Needs the firmware where q / cal start from the rest pose (2026-11-24 or later): the script checks for it.
param(
  [Parameter(Mandatory = $true)][ValidateSet("sync", "t4", "t5", "t6", "t7", "t8", "t11", "t12", "monitor", "ramp")][string]$Test,
  [string]$Port = "COM7",
  [ValidateSet("L", "R")][string]$Leg = "L",
  [ValidateSet("right", "left")][string]$Forward = "right",
  [int]$Camera = 1,
  [int]$Cycles = 0,
  [double]$Seconds = 60,
  [double]$MinStartV = 3.7,
  [double]$MinV = 3.4,
  [switch]$Watchdog,
  [switch]$Show,
  [switch]$NoVideo,
  [switch]$NoSync,
  [switch]$NoAnalyse
)
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$logDir = Join-Path $here "logs_cam"
New-Item -ItemType Directory -Force $logDir | Out-Null
$stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$base = Join-Path $logDir "smv_${Test}_${Leg}_$stamp"
$serLog = "${base}_serial.log"
if ($Cycles -le 0) { $Cycles = @{ t8 = 6; t11 = 3; t12 = 90 }[$Test]; if (-not $Cycles) { $Cycles = 0 } }

$script:lines = New-Object System.Collections.Generic.List[string]
$script:battMin = [double]::NaN; $script:battLast = [double]::NaN
$script:estopped = $false; $script:psetUsed = $false; $script:teleOn = $false; $script:lastState = ""
$script:nextBatt = [double]::MaxValue
$script:keysOk = $true
$t0 = [Diagnostics.Stopwatch]::StartNew()
$utf8 = New-Object System.Text.UTF8Encoding $false
$logW = New-Object System.IO.StreamWriter($serLog, $false, $utf8); $logW.AutoFlush = $true

function NowMs { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
function Log-Line([string]$dir, [string]$text) { $logW.WriteLine("$(NowMs) $dir $text") }
function Note([string]$text) { Log-Line "#" $text; Write-Host ("{0,7:F1}  {1}" -f $t0.Elapsed.TotalSeconds, $text) -ForegroundColor Cyan }

function Pump {
  while ($true) {
    try { $l = $sp.ReadLine().TrimEnd("`r") } catch [TimeoutException] { break }
    Log-Line "<" $l
    $script:lines.Add($l)
    if ($l -match '^\d+,([A-Z]+),') { $script:lastState = $Matches[1] }
    elseif ($l -match 'battery ([\d.]+) V') {
      $v = [double]$Matches[1]; $script:battLast = $v
      if ([double]::IsNaN($script:battMin) -or $v -lt $script:battMin) { $script:battMin = $v }
      Write-Host ("{0,7:F1}  battery {1:F2} V" -f $t0.Elapsed.TotalSeconds, $v)
    }
    elseif ($l -notmatch '^\d+,') { Write-Host ("{0,7:F1}  < {1}" -f $t0.Elapsed.TotalSeconds, $l) }
    if (-not $sp.IsOpen -or $sp.BytesToRead -eq 0) { break }
  }
}

function Send([string]$cmd) {
  $sp.Write($cmd + "`n"); Log-Line ">" $cmd
  Write-Host ("{0,7:F1}  > {1}" -f $t0.Elapsed.TotalSeconds, $cmd) -ForegroundColor Yellow
}

function EStop([string]$why) {
  if ($script:estopped) { return }
  $sp.Write("x`n"); Log-Line ">" "x"; $script:estopped = $true
  Note "E-STOP: $why"
  throw "SMV-ESTOP: $why"
}

function Check-Stops {
  if ($script:keysOk) {
    try { if ([Console]::KeyAvailable) { [void][Console]::ReadKey($true); EStop "key pressed" } }
    catch [InvalidOperationException] { $script:keysOk = $false; Note "WARNING: console keys not readable here - no key E-STOP. Use the app's E-STOP." }
  }
  if (Test-Path "$base.estop") { EStop ("watchdog: " + (Get-Content "$base.estop" -Raw)) }
  if (-not [double]::IsNaN($script:battLast) -and $script:battLast -lt $MinV) { throw "SMV-ABORT: battery $($script:battLast) V below $MinV V" }
}

# wait, reading the port and watching the stops; asks for the battery every 20 s
function Wait-S([double]$sec) {
  $end = $t0.Elapsed.TotalSeconds + $sec
  while ($t0.Elapsed.TotalSeconds -lt $end) {
    Pump; Check-Stops
    if ($t0.Elapsed.TotalSeconds -ge $script:nextBatt) { Send "i"; $script:nextBatt = $t0.Elapsed.TotalSeconds + 20 }
  }
}

# send and wait for a reply line matching ok/err; returns the matching line or $null
function Ask([string]$cmd, [string]$pattern, [double]$timeout = 2.0) {
  $n0 = $script:lines.Count; Send $cmd
  $end = $t0.Elapsed.TotalSeconds + $timeout
  while ($t0.Elapsed.TotalSeconds -lt $end) {
    Pump; Check-Stops
    for ($k = $n0; $k -lt $script:lines.Count; $k++) { if ($script:lines[$k] -match $pattern) { return $script:lines[$k] } }
  }
  return $null
}
function Must([string]$cmd, [string]$pattern, [string]$what) {
  $r = Ask $cmd $pattern 2.5
  if (-not $r -or $r -match '^err ') { throw "SMV-ABORT: $what ($cmd -> $r)" }
  return $r
}
function PGet([string]$name) {
  $r = Ask "pget $name" "^(pv $name |err pget)" 2.0
  if ($r -match "^pv $name (\S+)") { return [double]$Matches[1] }
  throw "SMV-ABORT: pget $name failed ($r)"
}

# joint commands in calibration mode, with the foot-tab guard (the firmware refuses < 7 deg; this refuses < 10)
$script:q = @(0.0, 0.0, 0.0, 0.0)
function Q([int]$j, [double]$deg, [double]$hold = 2.0) {
  $n = $script:q.Clone(); $n[$j] = $deg
  if (($n[0] - $n[2]) * $script:order -lt 10) { throw "SMV-ABORT: plan error: q $j $deg puts the hips $([math]::Abs($n[0] - $n[2])) deg apart / crossed" }
  $r = Ask "q $j $deg" "^(ok q|err q|unknown command)" 2.0
  if ($r -ne "ok q") { throw "SMV-ABORT: q $j $deg refused ($r)" }
  $script:q = $n
  Wait-S $hold
}

$sp = $null; $cam = $null; $result = "PASS-RUN"; $why = ""
try {
  Note "test $Test, leg $Leg, forward $Forward, port $Port -> $base"
  $sp = New-Object System.IO.Ports.SerialPort $Port, 115200, "None", 8, "One"
  $sp.DtrEnable = $true; $sp.RtsEnable = $true; $sp.NewLine = "`n"; $sp.ReadTimeout = 50
  for ($k = 0; $k -lt 20; $k++) { try { $sp.Open(); break } catch { Start-Sleep -Milliseconds 300 } }
  if (-not $sp.IsOpen) { throw "SMV-ABORT: could not open $Port (close the Arduino IDE / serial monitor)" }
  Wait-S 1.0
  Check-Stops

  # telemetry on (t toggles: make sure it ends up on)
  $h = Ask "t" "^ms,state,gait" 1.5
  if (-not $h) { $h = Ask "t" "^ms,state,gait" 1.5 }
  if (-not $h) { throw "SMV-ABORT: no telemetry header" }
  $script:teleOn = $true
  Wait-S 0.5
  $ver = Ask "ver" "^ver " 2.0
  Note "firmware: $ver   state $($script:lastState)"

  if ($Test -ne "monitor") {
    $null = Must "i" "^(ok i|err i)" "status"
    Wait-S 0.3
    if ([double]::IsNaN($script:battLast)) { Note "battery: not reported (carrier?)" }
    elseif ($script:battLast -lt $MinStartV) { throw "SMV-ABORT: battery $($script:battLast) V, need >= $MinStartV V to start" }
    $script:nextBatt = $t0.Elapsed.TotalSeconds + 20
    $rp = @((PGet "rp_lh"), (PGet "rp_lk"), (PGet "rp_rh"), (PGet "rp_rk"))
    $script:order = if ($rp[0] -ge $rp[2]) { 1 } else { -1 }   # +1: left hip ahead in the rest pose
    $nearH = if ($Leg -eq "L") { 0 } else { 2 }; $nearK = $nearH + 1
    $away = if ($Leg -eq "L") { $script:order } else { -$script:order }   # moving the near hip this way opens the split
    if (@("t7", "t8", "t11", "t12") -contains $Test) {
      if ((PGet "ori") -ne 1) { throw "SMV-ABORT: IMU orientation not calibrated (o) - do it before mounting the robot" }
    }
    switch ($script:lastState) {
      "HOLD" { }
      "LIMP" { $null = Must "r" "^(ok r|err r)" "reset"; Wait-S 1.0 }
      "FALLEN" { $null = Must "r" "^(ok r|err r)" "reset"; Wait-S 1.0 }
      "RUN" { Send "s"; Wait-S 2.0; Send "h"; Wait-S 2.0 }
      default { throw "SMV-ABORT: robot in state '$($script:lastState)': send h yourself (from the app) and start again" }
    }
    $script:q = $rp.Clone()
  }

  if (-not $NoVideo) {
    $pyArgs = @("`"$here\track_joints.py`"", "record", "--out", "`"$base`"", "--camera", $Camera, "--seconds", 3600,
                "--leg", $Leg, "--forward", $Forward)
    if ($Show) { $pyArgs += "--show" }
    if ($Watchdog) { $pyArgs += @("--watch", "`"$serLog`"") }
    $cam = Start-Process -FilePath "py" -ArgumentList (@("-3") + $pyArgs) -PassThru -NoNewWindow
    $end = $t0.Elapsed.TotalSeconds + 15
    while (-not (Test-Path "${base}_frames.csv") -and $t0.Elapsed.TotalSeconds -lt $end -and -not $cam.HasExited) { Wait-S 0.2 }
    if (-not (Test-Path "${base}_frames.csv")) { throw "SMV-ABORT: the camera did not start (see the message above)" }
    Wait-S 1.5
  }

  if ($Test -ne "monitor" -and -not $NoSync) {
    # sync wiggle: near hip 5 deg away from the other leg and back, twice (also proves q / cal start from the rest pose)
    $r = Ask "q $nearH $($rp[$nearH])" "^(ok q|err q|unknown command)" 2.0
    if ($r -ne "ok q") { throw "SMV-ABORT: this firmware has no safe q (reply '$r'): upload the 2026-11-24 build, or use -NoSync" }
    Note "sync wiggle"
    Wait-S 1.0
    for ($k = 0; $k -lt 2; $k++) { Q $nearH ($rp[$nearH] + 5 * $away) 0.6; Q $nearH $rp[$nearH] 0.8 }
    Send "h"; Wait-S 1.0
  }

  Note "BEGIN $Test"
  switch ($Test) {
    "sync" { }
    "monitor" { Note "monitoring $Seconds s (any key = E-STOP)"; Wait-S $Seconds }
    "t4" { Note "T4 rest hold 60 s"; Wait-S 60 }
    "t5" {
      Note "T5 joint steps, leg $Leg"
      $null = Ask "q $nearH $($rp[$nearH])" "^(ok q|err q)" 2.0; Wait-S 1.0       # enter calibration at the rest pose
      $far = 2 - $nearH
      # hip: park the far hip 17.5 deg further away first, then +5 -5 +15 -15 (+ = the joint's own + way) and back
      Note "T5 hip $nearH"
      Q $far ($rp[$far] - 17.5 * $away) 1.5
      foreach ($d in @(5, -5, 15, -15, 0)) { Q $nearH ($rp[$nearH] + $d) 2.0 }
      Q $far $rp[$far] 1.5
      # knee: swing the near hip 22.5 deg away so the bent shin clears the other foot, then -5 -15 -30 +5 0
      Note "T5 knee $nearK"
      Q $nearH ($rp[$nearH] + 22.5 * $away) 1.5
      foreach ($d in @(-5, -15, -30, 5, 0)) { Q $nearK ($rp[$nearK] + $d) 2.0 }
      Q $nearH $rp[$nearH] 1.5
      Send "h"; Wait-S 1.0
    }
    "ramp" {
      # slow ramp: 1 deg steps, 1 s each (1 deg/s), near hip then near knee, out and back. Scored by ramp_analyse.py.
      Note "RAMP 1 deg/s, leg $Leg"
      $null = Ask "q $nearH $($rp[$nearH])" "^(ok q|err q)" 2.0; Wait-S 1.5
      $h0 = $rp[$nearH]; $hLo = $h0 - 20 * $away * -1; $hHi = $h0 - 5 * $away * -1
      # hip: away from the other leg 20 deg, then back to 5 deg short of the split guard on the other side, then home
      $path = @()
      for ($d = 1; $d -le 20; $d++) { $path += $h0 + $away * $d }
      for ($d = 19; $d -ge -5; $d--) { $path += $h0 + $away * $d }
      for ($d = -4; $d -le 0; $d++) { $path += $h0 + $away * $d }
      Note "RAMP hip $nearH from $h0"
      foreach ($v in $path) { Q $nearH ([math]::Round($v, 2)) 1.0 }
      Wait-S 1.0
      Note "RAMP knee $nearK"
      $k0 = $rp[$nearK]
      for ($d = 1; $d -le 40; $d++) { Q $nearK ($k0 - $d) 1.0 }
      for ($d = 39; $d -ge -5; $d--) { Q $nearK ($k0 - $d) 1.0 }
      for ($d = -4; $d -le 0; $d++) { Q $nearK ($k0 - $d) 1.0 }
      Wait-S 1.0
      Send "h"; Wait-S 1.0
    }
    "t6" {
      Note "T6 E-STOP timing: near leg raised and bent, then x"
      $null = Ask "q $nearH $($rp[$nearH])" "^(ok q|err q)" 2.0; Wait-S 1.0
      Q $nearH ($rp[$nearH] + 22.5 * $away) 1.0
      Q $nearK -40 2.0
      Send "x"; $script:estopped = $true; Wait-S 3.0
      $null = Must "r" "^(ok r|err r)" "reset after the E-STOP"; Wait-S 2.0
      $script:estopped = $false
    }
    "t7" {
      Note "T7 unlock glide (rest -> start pose), then T9 rest glide"
      $null = Must "u" "^(ok u|err u)" "unlock"; Wait-S 3.0
      Send "h"; Wait-S 2.5
      $null = Must "l" "^(ok l|err l)" "lock"
    }
    { @("t8", "t11", "t12") -contains $_ } {
      Note "$Test gait in the air: $Cycles cycles"
      if ($Test -ne "t11") { $null = Must "pset k_scale 0" "^(ok pset|err pset)" "k_scale 0"; $script:psetUsed = $true }
      $null = Must "pset fall_p 60" "^(ok pset|err pset)" "fall_p 60"; $script:psetUsed = $true
      $null = Must "u" "^(ok u|err u)" "unlock"; Wait-S 2.0
      $null = Must "w" "^(ok w|err w)" "walk"; Wait-S (1.0 + 3.2 * $Cycles)
      Send "s"; Wait-S 3.0
      Send "h"; Wait-S 2.5
      # restore k_scale / fall_p: the saved values, or config.h's (pdef) when nothing is saved (after a USB upload)
      $r = Ask "pload" "^(ok pload|err pload)" 2.5
      if ($r -match "nothing_saved") { $null = Must "pdef" "^(ok pdef|err pdef)" "pdef" }
      elseif (-not $r -or $r -match "^err ") { throw "SMV-ABORT: pload ($r)" }
      $script:psetUsed = $false; Wait-S 0.5
      $null = Must "l" "^(ok l|err l)" "lock"
      Note ("after pload: k_scale {0}, fall_p {1}" -f (PGet "k_scale"), (PGet "fall_p"))
    }
  }
  Note "END $Test"
  Send "i"; Wait-S 1.0
}
catch {
  $why = $_.Exception.Message
  if ($why -match '^SMV-ESTOP') { $result = "ESTOP" } elseif ($why -match '^SMV-ABORT') { $result = "ABORT" } else { $result = "ERROR" }
  Note "$result : $why"
}
finally {
  if ($sp -and $sp.IsOpen) {
    try {
      if (-not $script:estopped -and $result -ne "PASS-RUN" -and $Test -ne "monitor") {
        Note "making safe: stop, rest pose, restore settings, lock"
        $sp.Write("s`n"); Log-Line ">" "s"; Start-Sleep -Milliseconds 2000
        $sp.Write("h`n"); Log-Line ">" "h"; Start-Sleep -Milliseconds 2000
        if ($script:psetUsed) { $sp.Write("pload`n"); Log-Line ">" "pload"; Start-Sleep -Milliseconds 500
                                $sp.Write("pdef`n"); Log-Line ">" "pdef (in case nothing is saved)"; Start-Sleep -Milliseconds 500 }
        $sp.Write("l`n"); Log-Line ">" "l"; Start-Sleep -Milliseconds 300
      }
      if ($script:teleOn) { $sp.Write("t`n"); Log-Line ">" "t" }
      Start-Sleep -Milliseconds 300
      try { Pump } catch { }
    } catch { Note "could not make safe over USB: $($_.Exception.Message) - use the app's E-STOP" }
    $sp.Close()
  }
  if ($cam) {
    New-Item -ItemType File -Force "$base.stop_rec" | Out-Null
    if (-not $cam.WaitForExit(15000)) { Note "camera process did not stop"; Stop-Process -Id $cam.Id -Force }
    Remove-Item "$base.stop_rec" -ErrorAction SilentlyContinue
  }
  $runMeta = [ordered]@{ test = $Test; leg = $Leg; forward = $Forward; port = $Port; camera = $Camera; cycles = $Cycles
    result = $result; reason = $why; battery_min_V = $script:battMin; battery_last_V = $script:battLast
    seconds = [math]::Round($t0.Elapsed.TotalSeconds, 1); video = [bool]$cam; watchdog = [bool]$Watchdog; started = $stamp }
  ($runMeta | ConvertTo-Json) | Out-File -Encoding utf8 "${base}_run.json"
  $logW.Close()
  Write-Host "run: $result  $why" -ForegroundColor $(if ($result -eq "PASS-RUN") { "Green" } else { "Red" })
  Write-Host "log: $serLog"
}

if ($cam -and -not $NoAnalyse -and (Test-Path "$base.mp4")) {
  & py -3 "$here\track_joints.py" analyse "$base"
  if ($Test -eq "ramp") { & py -3 "$here\ramp_analyse.py" "$base" } else { & py -3 "$here\compare_smv.py" "$base" }
}
