# log-metrics.ps1 - records GPU, RAM and disk activity to a CSV while you use the model.
# Start this, then chat or run benchmark.ps1 in another window. Stop early with Ctrl+C.
param(
    [int]$Seconds = 180,
    [string]$OutFile = ""
)
. "$PSScriptRoot\common.ps1"

$root = Split-Path $PSScriptRoot -Parent
if ($OutFile -eq "") {
    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $OutFile = Join-Path $root "logs\metrics-$stamp.csv"
}
New-Item -ItemType Directory -Force -Path (Split-Path $OutFile -Parent) | Out-Null
$hasSmi = [bool](Get-Command nvidia-smi -ErrorAction SilentlyContinue)
if (-not $hasSmi) { Write-Warn2 "nvidia-smi not found; GPU columns will be empty." }

"timestamp,gpu_mem_used_mib,gpu_mem_total_mib,gpu_util_pct,gpu_temp_c,gpu_power_w,ram_used_gb,ram_total_gb,disk_read_mb_per_s,disk_active_pct" |
    Out-File -FilePath $OutFile -Encoding ascii

Write-Step "Logging for $Seconds seconds to $OutFile  (Ctrl+C to stop)"
$end = (Get-Date).AddSeconds($Seconds)
while ((Get-Date) -lt $end) {
    $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $g = @("", "", "", "", "")
    if ($hasSmi) {
        $line = & nvidia-smi --query-gpu=memory.used,memory.total,utilization.gpu,temperature.gpu,power.draw --format=csv,noheader,nounits 2>$null | Select-Object -First 1
        if ($line) { $g = $line.Split(",") | ForEach-Object { $_.Trim() } }
    }
    $os = Get-CimInstance Win32_OperatingSystem
    $ramTotal = [math]::Round($os.TotalVisibleMemorySize / 1MB, 2)
    $ramUsed  = [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / 1MB, 2)
    $diskRead = ""; $diskPct = ""
    try {
        $c = Get-Counter '\PhysicalDisk(_Total)\Disk Read Bytes/sec', '\PhysicalDisk(_Total)\% Disk Time' -SampleInterval 1 -MaxSamples 1 -ErrorAction Stop
        $diskRead = [math]::Round($c.CounterSamples[0].CookedValue / 1MB, 1)
        $diskPct  = [math]::Round([math]::Min($c.CounterSamples[1].CookedValue, 100), 0)
    } catch { Start-Sleep -Seconds 1 }
    ("{0},{1},{2},{3},{4},{5},{6},{7},{8},{9}" -f $ts, $g[0], $g[1], $g[2], $g[3], $g[4], $ramUsed, $ramTotal, $diskRead, $diskPct) |
        Out-File -FilePath $OutFile -Encoding ascii -Append
    Start-Sleep -Seconds 1
}
Write-Ok "Saved $OutFile"
