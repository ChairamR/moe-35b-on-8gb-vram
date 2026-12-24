# run-model.ps1 - starts Magnitude if needed and loads the model.
param([switch]$Quiet, [int]$TimeoutMinutes = 25)
. "$PSScriptRoot\common.ps1"

if (-not $Quiet) { Write-Step "Loading $ModelId" }
if (-not (Test-MagnitudeInstalled)) { Refresh-Path }
if (-not (Test-MagnitudeInstalled)) { Write-Fail "Magnitude is not installed. Run Run-Setup.bat first."; exit 1 }
if (-not (Start-MagnitudeIfNeeded)) { Write-Fail "Could not reach Magnitude. Open the app and try again."; exit 1 }

$status = Get-ModelStatus $ModelId
if (-not $status) { Write-Fail "The model is not downloaded. Run Run-Setup.bat first."; exit 1 }
if ($status -match "^Running") { Write-Ok "Model is already running"; exit 0 }

$r = Invoke-Magnitude models load $ModelId
Write-Host $r.Output
if ($r.ExitCode -ne 0) {
    Write-Fail "Magnitude refused to load the model."
    Write-Host "    Try: close browsers/launchers, restart the PC, or use a smaller context:"
    Write-Host "         .\scripts\setup.ps1 -Context 4k"
    exit 1
}

$deadline = (Get-Date).AddMinutes($TimeoutMinutes)
while ((Get-Date) -lt $deadline) {
    $status = Get-ModelStatus $ModelId
    Write-Host ("    Status: {0}" -f $status)
    if ($status -match "^Running") { Write-Ok "Model is running"; exit 0 }
    if ($status -match "^Failed")  { Write-Fail "Load failed: $status"; exit 1 }
    Start-Sleep -Seconds 10
}
Write-Fail "Timed out waiting for the model to load."
exit 1
