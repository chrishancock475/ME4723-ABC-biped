# serial_live.ps1 - live serial console for the Arduino in a terminal: shows everything the board prints, sends what you
# type (Enter), optionally sends a start command, logs everything. Stops at -StopOn text, after -Minutes, or Ctrl+C.
#   .\serial_live.ps1 -Port COM3 -Start c -StopOn "GYRO_SCALE" -Log gyro_cal.log
param([string]$Port = "COM3", [int]$Baud = 115200, [string]$Start = "", [string]$StopOn = "", [double]$Minutes = 10, [string]$Log = "serial_live.log")
$sp = New-Object System.IO.Ports.SerialPort $Port, $Baud, "None", 8, "One"
$sp.DtrEnable = $true; $sp.RtsEnable = $true; $sp.NewLine = "`n"; $sp.ReadTimeout = 50
for ($k = 0; $k -lt 30; $k++) { try { $sp.Open(); break } catch { Start-Sleep -Milliseconds 300 } }
if (-not $sp.IsOpen) { Write-Host "could not open $Port"; exit 1 }
$logPath = Join-Path $PSScriptRoot $Log
"" | Set-Content $logPath -Encoding utf8
$t0 = [Diagnostics.Stopwatch]::StartNew(); $typed = ""; $stop = $false
Write-Host "Connected to $Port. Type a command and press Enter to send it; Ctrl+C to quit." -ForegroundColor Cyan
Start-Sleep -Milliseconds 800
if ($Start) { $sp.Write($Start + "`n"); Write-Host ">> $Start" -ForegroundColor Yellow; Add-Content $logPath ">> $Start" }
try {
  while (-not $stop -and $t0.Elapsed.TotalMinutes -lt $Minutes) {
    try {
      $l = $sp.ReadLine().TrimEnd("`r")
      $c = if ($l -match 'FAIL') { 'Red' } elseif ($l -match 'PASS|scale|bias') { 'Green' } elseif ($l -match 'ignored') { 'DarkYellow' } else { 'Gray' }
      Write-Host $l -ForegroundColor $c; Add-Content $logPath $l
      if ($StopOn -and $l -match [regex]::Escape($StopOn)) { $stop = $true }
    } catch [TimeoutException] { }
    while ([Console]::KeyAvailable) {
      $k = [Console]::ReadKey($true)
      if ($k.Key -eq 'Enter') { $sp.Write($typed + "`n"); Write-Host ">> $typed" -ForegroundColor Yellow; Add-Content $logPath ">> $typed"; $typed = "" }
      elseif ($k.Key -eq 'Backspace') { if ($typed.Length) { $typed = $typed.Substring(0, $typed.Length - 1) } }
      else { $typed += $k.KeyChar }
    }
  }
} finally { Start-Sleep -Milliseconds 500; while ($sp.BytesToRead) { $l = $sp.ReadExisting(); Write-Host $l; Add-Content $logPath $l }; $sp.Close(); Write-Host "serial port closed - log: $logPath" -ForegroundColor Cyan }
