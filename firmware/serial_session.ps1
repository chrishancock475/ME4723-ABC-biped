# serial_session.ps1 - talk to the Arduino over USB serial from a script: open the port (DTR on, so the sketch's
# "wait for Serial" ends), print everything it sends, send commands at given times.
#   .\serial_session.ps1 -Port COM3 -Seconds 20 -Send @("2:a", "12:r")     (send "a" at 2 s, "r" at 12 s)
param([string]$Port = "COM3", [int]$Baud = 115200, [double]$Seconds = 15, [string[]]$Send = @(), [string]$Log = "", [string]$StopOn = "")
$sp = New-Object System.IO.Ports.SerialPort $Port, $Baud, "None", 8, "One"
$sp.DtrEnable = $true; $sp.RtsEnable = $true; $sp.NewLine = "`n"; $sp.ReadTimeout = 100
$plan = @($Send | ForEach-Object { $i = $_.IndexOf(':'); [pscustomobject]@{ t = [double]$_.Substring(0, $i); cmd = $_.Substring($i + 1); done = $false } })
$t0 = [Diagnostics.Stopwatch]::StartNew()
for ($k = 0; $k -lt 30; $k++) { try { $sp.Open(); break } catch { Start-Sleep -Milliseconds 300 } }   # port reappears after a reset
if (-not $sp.IsOpen) { throw "could not open $Port" }
$out = New-Object System.Collections.Generic.List[string]
if ($Log) { "" | Set-Content -Path $Log -Encoding utf8 }      # written line by line, so it can be watched live (Get-Content -Wait)
try {
  while ($t0.Elapsed.TotalSeconds -lt $Seconds) {
    foreach ($p in $plan) { if (-not $p.done -and $t0.Elapsed.TotalSeconds -ge $p.t) { $sp.Write($p.cmd + "`n"); $p.done = $true; $line = ('{0,6:F1} >> {1}' -f $t0.Elapsed.TotalSeconds, $p.cmd); $out.Add($line); Write-Output $line; if ($Log) { Add-Content -Path $Log -Value $line } } }
    try { $l = $sp.ReadLine().TrimEnd("`r"); $line = ('{0,6:F1}  {1}' -f $t0.Elapsed.TotalSeconds, $l); $out.Add($line); Write-Output $line; if ($Log) { Add-Content -Path $Log -Value $line } } catch [TimeoutException] { }
    if ($StopOn -and $out.Count -and $out[$out.Count - 1] -match [regex]::Escape($StopOn)) { Start-Sleep -Milliseconds 300; break }
  }
} finally { $sp.Close() }
