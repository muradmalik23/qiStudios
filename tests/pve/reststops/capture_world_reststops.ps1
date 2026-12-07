<#
.SYNOPSIS
  Real-world Vulkan capture of rest stop storefronts in the 1:1 campus (holds .tools\capture.lock).
.EXAMPLE
  powershell -File tests/pve/reststops/capture_world_reststops.ps1
  powershell -File tests/pve/reststops/capture_world_reststops.ps1 -Ids "ford,windsor" -Extra "front_dist=20"
  Output: build/logs/reststops/shots/world_<id>_front.png / _aerial.png ; log build/logs/reststops/capture_world_<stamp>.log
#>
param(
    [string]$Ids = "ford,chickfila_frieda_parker,pmu_food_hall,windsor,petes_za,earhart",
    [string[]]$Extra = @(),
    [int]$Width = 1920,
    [int]$Height = 1080,
    [int]$LockWaitMinutes = 40,
    [int]$TimeoutMinutes = 30
)
$ErrorActionPreference = "Stop"
$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..\..")).Path
$Godot = Join-Path $Repo ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$Lock = Join-Path $Repo ".tools\capture.lock"
$LogDir = Join-Path $Repo "build\logs\reststops"
New-Item -ItemType Directory -Force -Path (Join-Path $LogDir "shots") | Out-Null
$Stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$Log = Join-Path $LogDir "capture_world_$Stamp.log"
$deadline = (Get-Date).AddMinutes($LockWaitMinutes)
$haveLock = $false
while (-not $haveLock) {
    try {
        New-Item -ItemType File -Path $Lock -ErrorAction Stop | Out-Null
        Set-Content -Path $Lock -Value "reststops capture_world_reststops pid=$PID $(Get-Date -Format o)"
        $haveLock = $true
    } catch {
        if ((Get-Date) -gt $deadline) { Write-Error "capture.lock held too long: $(Get-Content $Lock -ErrorAction SilentlyContinue)"; exit 2 }
        Write-Host "[capture_rs] capture.lock held ($(Get-Content $Lock -ErrorAction SilentlyContinue)), retrying in 20 s..."
        Start-Sleep -Seconds 20
    }
}
$code = 1
try {
    $gargs = @("--path", $Repo, "--audio-driver", "Dummy", "--rendering-driver", "vulkan",
        "--resolution", "${Width}x${Height}", "--windowed", "--position", "0,0",
        "-s", "res://tests/pve/reststops/capture_world_reststops.gd", "--",
        "ids=$Ids", "width=$Width", "height_px=$Height") + $Extra
    $p = Start-Process -FilePath $Godot -ArgumentList $gargs -NoNewWindow -PassThru -RedirectStandardOutput $Log -RedirectStandardError "$Log.err"
    $null = $p.Handle
    if (-not $p.WaitForExit($TimeoutMinutes * 60 * 1000)) { $p.Kill(); $code = 3 } else { $code = $p.ExitCode }
    Get-Content "$Log.err" -ErrorAction SilentlyContinue | Select-String "SCRIPT ERROR|Parse Error" | Select-Object -First 20 | ForEach-Object { "[stderr] " + $_.Line }
    Get-Content $Log | Select-String "\[capture_rs\]|\[RestStops\]|SCRIPT ERROR" | ForEach-Object { $_.Line }
    Write-Host "[capture_rs] exit=$code log=$Log"
} finally {
    Remove-Item -Path $Lock -Force -ErrorAction SilentlyContinue
}
exit $code
