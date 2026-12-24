# setup.ps1 - installs Magnitude (if needed), downloads Qwen3.5-35B-A3B Q4_K_M, sets 8K context and loads it.
param(
    [switch]$SkipInstall,   # do not install Magnitude automatically
    [switch]$NoLoad,        # download only, do not load into memory
    [switch]$Yes,           # do not ask for confirmation
    [string]$Context = ""   # e.g. 4k, 8k, 16k (default 8k)
)
. "$PSScriptRoot\common.ps1"
. "$PSScriptRoot\check-system.ps1"
if ($Context -eq "") { $Context = $DefaultContext }

Write-Host ""
Write-Host "Qwen3.5-35B-A3B (Q4_K_M, 22.9 GB) local setup" -ForegroundColor White
Write-Host "Model: $ModelId"

# 1. System check
$sysOk = Test-System
if (-not $sysOk) { Write-Fail "Fix the problem above and run this again."; exit 1 }
if (-not $Yes) {
    $a = Read-Host "`nContinue with install and a 22.9 GB download? (y/N)"
    if ($a -notmatch "^[yY]") { Write-Host "Cancelled."; exit 0 }
}

# 2. Install Magnitude
Write-Step "Checking for Magnitude"
if (-not (Test-MagnitudeInstalled)) {
    Refresh-Path
}
if (-not (Test-MagnitudeInstalled)) {
    if ($SkipInstall) { Write-Fail "Magnitude is not installed and -SkipInstall was given."; exit 1 }
    Write-Host "    Magnitude is not installed."
    Write-Host "    Official installer: https://magnitude.dev/install.ps1"
    Write-Host "    Docs: https://docs.magnitude.dev/installation/windows.md"
    if (-not $Yes) {
        $a = Read-Host "    Download and run the official installer now? (y/N)"
        if ($a -notmatch "^[yY]") { Write-Host "Cancelled. Install Magnitude manually, then run this again."; exit 0 }
    }
    & ([scriptblock]::Create((Invoke-RestMethod https://magnitude.dev/install.ps1))) -Desktop
    Refresh-Path
    if (-not (Test-MagnitudeInstalled)) {
        Write-Fail "Magnitude was installed but this window cannot find it yet. Close this window, open a new one, and run Run-Setup.bat again."
        exit 1
    }
}
$ver = (& magnitude --version 2>&1 | Out-String).Trim()
Write-Ok "Magnitude found ($ver)"

# 3. Make sure it is running
Write-Step "Starting Magnitude"
if (-not (Start-MagnitudeIfNeeded)) {
    Write-Fail "Could not reach Magnitude. Open the Magnitude app manually, wait for it to start, then run this again."
    exit 1
}
Write-Ok "Magnitude is running"

# 4. Download the model
Write-Step "Downloading the model (22.9 GB, this can take a long time)"
$status = Get-ModelStatus $ModelId
if ($status -and $status -notmatch "^Failed") {
    Write-Ok "Model already known to Magnitude (status: $status)"
} else {
    $r = Invoke-Magnitude models pull $ModelPull
    Write-Host $r.Output
    if ($r.ExitCode -ne 0) { Write-Fail "Download command failed (see above)."; exit 1 }
}
$deadline = (Get-Date).AddHours(6)
$misses = 0
while ($true) {
    $status = Get-ModelStatus $ModelId
    if (-not $status) {
        $misses++
        if ($misses -gt 6) { Write-Fail "Magnitude does not list the model. Run 'magnitude models list' to check."; exit 1 }
    } else {
        Write-Host ("    Status: {0}" -f $status)
        if ($status -match "^(Ready|Unloaded|Running)") { break }
        if ($status -match "^Failed") { Write-Fail "Download failed: $status"; exit 1 }
    }
    if ((Get-Date) -gt $deadline) { Write-Fail "Timed out waiting for the download."; exit 1 }
    Start-Sleep -Seconds 30
}
Write-Ok "Model downloaded"

# 5. Set context
Write-Step "Setting context window to $Context"
$r = Invoke-Magnitude models context $ModelId $Context
Write-Host $r.Output
if ($r.ExitCode -ne 0) { Write-Warn2 "Could not set the context. Magnitude will use its default." }

if ($NoLoad) { Write-Host "`nDone (download only). Load later with scripts\run-model.ps1"; exit 0 }

# 6. Load
Write-Step "Loading the model (the first load can take several minutes)"
& "$PSScriptRoot\run-model.ps1" -Quiet
if ($LASTEXITCODE -ne 0) { exit 1 }

Write-Host ""
Write-Host "All done. Next steps:" -ForegroundColor Green
Write-Host "  - Chat in the Magnitude app (open it with:  magnitude app open)"
Write-Host "  - Or test from PowerShell:   .\scripts\test-chat.ps1 -Prompt 'Hello'"
Write-Host "  - Measure your machine:      .\scripts\log-metrics.ps1  and  .\scripts\benchmark.ps1"
