# test-chat.ps1 - sends one prompt to the local model through Magnitude's OpenAI-compatible API.
param(
    [string]$Prompt = "Introduce yourself in one sentence.",
    [int]$MaxTokens = 1024,
    [int]$TimeoutSec = 900
)
. "$PSScriptRoot\common.ps1"

Write-Step "Contacting the local API at $ApiBase"
try {
    $apiId = Get-ApiModelId
} catch {
    Write-Fail "Cannot reach the API. Is Magnitude running? Try: .\scripts\run-model.ps1"
    exit 1
}
if (-not $apiId) { Write-Fail "The API lists no models. Run .\scripts\run-model.ps1"; exit 1 }
Write-Ok "Using model id: $apiId"
Write-Host "    (The first request loads the model and can take a few minutes.)"

try {
    $r = Send-Chat -ApiModelId $apiId -Prompt $Prompt -MaxTokens $MaxTokens -TimeoutSec $TimeoutSec
} catch {
    Write-Fail "Request failed: $($_.Exception.Message)"
    exit 1
}

Write-Host ""
Write-Host "Prompt:  $Prompt" -ForegroundColor White
Write-Host "Answer:" -ForegroundColor White
if ($r.Content) { Write-Host $r.Content } else { Write-Warn2 "Empty answer. Raw response:"; $r.Raw | ConvertTo-Json -Depth 6 }
Write-Host ""
Write-Host ("Time: {0} s   Prompt tokens: {1}   Completion tokens: {2}" -f $r.Seconds, $r.PromptTokens, $r.CompletionTokens)
if ($r.CompletionTokens -and $r.Seconds -gt 0) {
    Write-Host ("End-to-end speed: {0} tok/s (includes waiting and any model 'thinking'; not the same as Magnitude's decode readout)" -f [math]::Round($r.CompletionTokens / $r.Seconds, 1))
}
