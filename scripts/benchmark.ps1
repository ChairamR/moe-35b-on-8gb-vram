# benchmark.ps1 - runs the prompts in prompts\prompts.txt against the local model and saves timings + answers.
# Speeds here are END-TO-END (request sent -> full answer received). They include model 'thinking'
# and are not the same as the Prefill/Decode numbers shown by the Magnitude app.
param(
    [int]$Runs = 1,
    [int]$MaxTokens = 2048,
    [string]$PromptFile = ""
)
. "$PSScriptRoot\common.ps1"

$root = Split-Path $PSScriptRoot -Parent
if ($PromptFile -eq "") { $PromptFile = Join-Path $root "prompts\prompts.txt" }
if (-not (Test-Path $PromptFile)) { Write-Fail "Prompt file not found: $PromptFile"; exit 1 }

try { $apiId = Get-ApiModelId } catch { Write-Fail "Cannot reach the API. Run .\scripts\run-model.ps1 first."; exit 1 }
if (-not $apiId) { Write-Fail "The API lists no models."; exit 1 }

$prompts = Get-Content -Path $PromptFile -Encoding UTF8 |
    Where-Object { $_.Trim() -ne "" -and -not $_.TrimStart().StartsWith("#") } |
    ForEach-Object { $_.Replace("\n", "`n") }

$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$csv = Join-Path $root "results\benchmark-$stamp.csv"
$md  = Join-Path $root "results\answers-$stamp.md"
New-Item -ItemType Directory -Force -Path (Split-Path $csv -Parent) | Out-Null

Write-Step "Running $($prompts.Count) prompts x $Runs run(s) on $apiId"
Write-Host "    The first request loads the model and may take a few minutes."

$rows = @()
"# Answers ($stamp)`n`nGrade each answer by hand (correct / partly correct / incorrect).`n" | Out-File -FilePath $md -Encoding utf8
$n = 0
foreach ($p in $prompts) {
    $n++
    for ($run = 1; $run -le $Runs; $run++) {
        Write-Host ("    [{0}/{1}] run {2}: {3}" -f $n, $prompts.Count, $run, ($p.Substring(0, [math]::Min(60, $p.Length)).Replace("`n", " ")))
        try {
            $r = Send-Chat -ApiModelId $apiId -Prompt $p -MaxTokens $MaxTokens
            $tps = $null
            if ($r.CompletionTokens -and $r.Seconds -gt 0) { $tps = [math]::Round($r.CompletionTokens / $r.Seconds, 1) }
            $rows += [pscustomobject]@{
                prompt_no = $n; run = $run; seconds = $r.Seconds
                prompt_tokens = $r.PromptTokens; completion_tokens = $r.CompletionTokens; e2e_tok_per_s = $tps
                answer_chars = $r.Content.Length
            }
            "## Prompt $n (run $run)`n`n**Prompt:** $p`n`n**Answer:**`n`n$($r.Content)`n`n**Time:** $($r.Seconds) s | **Completion tokens:** $($r.CompletionTokens)`n`n---`n" |
                Out-File -FilePath $md -Encoding utf8 -Append
        } catch {
            Write-Warn2 "Request failed: $($_.Exception.Message)"
            $rows += [pscustomobject]@{ prompt_no = $n; run = $run; seconds = $null; prompt_tokens = $null; completion_tokens = $null; e2e_tok_per_s = $null; answer_chars = 0 }
        }
    }
}
$rows | Export-Csv -Path $csv -NoTypeInformation -Encoding UTF8

$speeds = @($rows | Where-Object { $_.e2e_tok_per_s } | ForEach-Object { [double]$_.e2e_tok_per_s } | Sort-Object)
Write-Host ""
if ($speeds.Count -gt 0) {
    $mid = [math]::Floor($speeds.Count / 2)
    if ($speeds.Count % 2 -eq 1) { $median = $speeds[$mid] } else { $median = ($speeds[$mid - 1] + $speeds[$mid]) / 2 }
    Write-Host ("End-to-end tok/s over {0} responses: min {1}, median {2}, max {3}" -f $speeds.Count, $speeds[0], [math]::Round($median, 1), $speeds[-1])
} else {
    Write-Warn2 "No speed could be computed (the API returned no token counts)."
}
Write-Ok "Timings: $csv"
Write-Ok "Answers: $md"
