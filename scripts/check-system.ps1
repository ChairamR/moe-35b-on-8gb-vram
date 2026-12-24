# check-system.ps1 - reports your hardware and warns if it is below what this project was tested on.
. "$PSScriptRoot\common.ps1"

function Test-System {
    $ok = $true
    Write-Step "Checking your computer"

    $os = Get-CimInstance Win32_OperatingSystem
    Write-Host ("    OS:     {0} (build {1})" -f $os.Caption, $os.BuildNumber)
    $cpu = (Get-CimInstance Win32_Processor | Select-Object -First 1).Name
    Write-Host "    CPU:    $cpu"

    $ramGB  = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
    $freeGB = [math]::Round($os.FreePhysicalMemory / 1MB, 1)
    Write-Host "    RAM:    $ramGB GB total, $freeGB GB free right now"
    if ($ramGB -lt $RecommendedRamGB - 1) {
        Write-Warn2 "This project was tested with $RecommendedRamGB GB RAM. With less, the model may be very slow or fail to load."
    } else {
        Write-Ok "RAM is at the tested level."
    }
    if ($freeGB -lt 10) {
        Write-Warn2 "Only $freeGB GB RAM is free. Close browsers and other apps before loading the model."
    }

    $smi = Get-Command nvidia-smi -ErrorAction SilentlyContinue
    if ($smi) {
        $line = (& nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader 2>$null | Select-Object -First 1)
        if ($line) {
            $parts = $line.Split(",") | ForEach-Object { $_.Trim() }
            $mib = 0
            if ($parts[1] -match "(\d+)") { $mib = [int]$Matches[1] }
            $vramGB = [math]::Round($mib / 1024, 1)
            Write-Host ("    GPU:    {0}, {1} GB VRAM, driver {2}" -f $parts[0], $vramGB, $parts[2])
            if ($vramGB -lt $RecommendedVramGB - 0.5) {
                Write-Warn2 "This project was tested with an $RecommendedVramGB GB GPU. With less VRAM, more of the model streams from RAM/SSD and it will be slower."
            } else {
                Write-Ok "GPU memory is at the tested level."
            }
        }
    } else {
        Write-Warn2 "nvidia-smi was not found. No NVIDIA GPU or driver detected. Magnitude can also use CPU or Vulkan GPUs, but this project was only tested on an NVIDIA RTX 5060 Laptop GPU."
    }

    $drive = (Split-Path $env:USERPROFILE -Qualifier).TrimEnd(":")
    $freeDisk = [math]::Round((Get-PSDrive -Name $drive).Free / 1GB, 1)
    Write-Host "    Disk:   $freeDisk GB free on drive ${drive}: (models are stored in $env:USERPROFILE\.magnitude)"
    if ($freeDisk -lt $MinFreeDiskGB) {
        Write-Fail "You need at least $MinFreeDiskGB GB free (the model file is 22.9 GB)."
        $ok = $false
    } else {
        Write-Ok "Enough disk space."
    }
    return $ok
}

if ($MyInvocation.InvocationName -ne ".") { [void](Test-System) }
