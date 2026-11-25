# smv_right.ps1 <test> [extra smv_run.ps1 arguments]
#   Run an SMV test on the RIGHT leg with today's camera setup (C270 = camera 1, robot forward = image left).
param([Parameter(Mandatory = $true)][string]$Test, [Parameter(ValueFromRemainingArguments = $true)]$Rest)
& (Join-Path $PSScriptRoot "smv_run.ps1") -Test $Test -Port COM7 -Leg R -Forward left -Camera 1 @Rest
