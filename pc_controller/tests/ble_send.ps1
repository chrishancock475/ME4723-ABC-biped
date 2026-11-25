# ble_send.ps1 "<cmd>" ["<cmd>" ...] [-Wait 2] [-Frame name]
#   Append commands for ble_console.m, wait, print the new robot lines, optionally save a C270 frame.
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Cmd, [double]$Wait = 2, [string]$Frame = "")
$dir = Join-Path $PSScriptRoot "logs_hw"
$out = Join-Path $dir "ble_out.txt"; $in = Join-Path $dir "ble_cmd.txt"
$n0 = (Get-Content $out).Count
foreach ($c in $Cmd) { Add-Content -Path $in -Value $c -Encoding ascii }
Start-Sleep -Seconds $Wait
Get-Content $out | Select-Object -Skip $n0
if ($Frame) {
  $f = Join-Path $PSScriptRoot "logs_cam\knee_zero\$Frame.jpg"
  New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null
  & py -3 (Join-Path $PSScriptRoot "grab_frame.py") $f 1 | Out-Null
  "frame: $f"
}
