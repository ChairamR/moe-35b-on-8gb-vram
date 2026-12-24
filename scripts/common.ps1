# common.ps1 - shared settings and helper functions (dot-sourced by the other scripts)
# Keep this file ASCII-only: Windows PowerShell 5.1 misreads non-ASCII in BOM-less files.

$ModelPull        = "unsloth/Qwen3.5-35B-A3B-GGUF:Q4_K_M"
$ModelId          = "hf:unsloth/Qwen3.5-35B-A3B-GGUF/Qwen3.5-35B-A3B-Q4_K_M.gguf"
$ApiBase          = "http://127.0.0.1:10100/inference/v1"
$DefaultContext   = "8k"
$MinFreeDiskGB    = 30
$RecommendedRamGB = 24
$RecommendedVramGB = 8

function Write-Step($msg) { Write-Host ""; Write-Host "==> $msg" -ForegroundColor Cyan }
function Write-Ok($msg)   { Write-Host "    [ok]    $msg" -ForegroundColor Green }
function Write-Warn2($msg){ Write-Host "    [warn]  $msg" -ForegroundColor Yellow }
function Write-Fail($msg) { Write-Host "    [error] $msg" -ForegroundColor Red }

function Refresh-Path {
    $m = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $u = [Environment]::GetEnvironmentVariable("Path", "User")
    $env:Path = "$m;$u"
}

function Test-MagnitudeInstalled {
    return [bool](Get-Command magnitude -ErrorAction SilentlyContinue)
}

# Runs: magnitude <args>. Returns ExitCode and Output text.
function Invoke-Magnitude {
    param([Parameter(ValueFromRemainingArguments = $true)][string[]]$CliArgs)
    $old = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $text = (& magnitude @CliArgs 2>&1 | Out-String)
    $code = $LASTEXITCODE
    $ErrorActionPreference = $old
    return [pscustomobject]@{ ExitCode = $code; Output = $text }
}

# Model commands only work while the Magnitude desktop app (or 'magnitude serve') is running.
function Start-MagnitudeIfNeeded {
    $r = Invoke-Magnitude models list
    if ($r.ExitCode -eq 0) { return $true }
    Write-Host "    Starting the Magnitude desktop app..."
    & magnitude app open | Out-Null
    for ($i = 0; $i -lt 30; $i++) {
        Start-Sleep -Seconds 4
        $r = Invoke-Magnitude models list
        if ($r.ExitCode -eq 0) { return $true }
    }
    return $false
}

# Reads the STATUS line of our model from 'magnitude models list'. Returns $null if not listed.
function Get-ModelStatus {
    param([string]$Id)
    $r = Invoke-Magnitude models list
    if ($r.ExitCode -ne 0) { return $null }
    $blocks = [regex]::Split($r.Output, "\r?\n\s*\r?\n")
    foreach ($b in $blocks) {
        if ($b.Contains($Id)) {
            $m = [regex]::Match($b, "STATUS\s+(.+)")
            if ($m.Success) { return $m.Groups[1].Value.Trim() }
        }
    }
    return $null
}

function Get-ApiModelId {
    $models = Invoke-RestMethod -Uri "$ApiBase/models" -TimeoutSec 30
    $ids = @($models.data | ForEach-Object { $_.id })
    $match = $ids | Where-Object { $_ -like "*Qwen3.5-35B*" } | Select-Object -First 1
    if (-not $match) { $match = $ids | Select-Object -First 1 }
    return $match
}

# Sends one chat request to the local OpenAI-compatible API.
function Send-Chat {
    param([string]$ApiModelId, [string]$Prompt, [int]$MaxTokens = 1024, [int]$TimeoutSec = 900)
    $body = @{
        model      = $ApiModelId
        messages   = @(@{ role = "user"; content = $Prompt })
        max_tokens = $MaxTokens
    } | ConvertTo-Json -Depth 6
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($body)
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $resp = Invoke-RestMethod -Method Post -Uri "$ApiBase/chat/completions" `
            -ContentType "application/json; charset=utf-8" -Body $bytes -TimeoutSec $TimeoutSec
    $sw.Stop()
    $content = ""
    if ($resp.choices -and $resp.choices[0].message) { $content = [string]$resp.choices[0].message.content }
    $ct = $null; $pt = $null
    if ($resp.usage) { $ct = $resp.usage.completion_tokens; $pt = $resp.usage.prompt_tokens }
    return [pscustomobject]@{
        Content = $content; Seconds = [math]::Round($sw.Elapsed.TotalSeconds, 2)
        CompletionTokens = $ct; PromptTokens = $pt; Raw = $resp
    }
}
