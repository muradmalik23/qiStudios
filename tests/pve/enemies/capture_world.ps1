<#
.SYNOPSIS
  Real-world Vulkan capture of enemies/bosses (holds .tools\capture.lock).
.EXAMPLE
  powershell -File tests/pve/enemies/capture_world.ps1 -Units "gridiron_juggernaut,apollo_mech" -Tag before
  powershell -File tests/pve/enemies/capture_world.ps1 -Units "delivery_bot,boiler_hound" -Tag before -Extra "dist=6","aerial=1"
  Output: build/screens/enemies/world/<Tag>/<unit>.png ; log build/logs/enemies/capture_world_<Tag>_<stamp>.log
#>
param(
    [string]$Units = "delivery_bot",
    [string]$Tag = "default",
    [string[]]$Extra = @(),
    [int]$Width = 1600,
    [int]$Height = 900,
    [int]$LockWaitMinutes = 30,
    [int]$TimeoutMinutes = 30
)
$ErrorActionPreference = "Stop"
$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..\..")).Path
$Godot = Join-Path $Repo ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$Lock = Join-Path $Repo ".tools\capture.lock"
$LogDir = Join-Path $Repo "build\logs\enemies"
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$Stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$Log = Join-Path $LogDir "capture_world_${Tag}_$Stamp.log"
$deadline = (Get-Date).AddMinutes($LockWaitMinutes)
$haveLock = $false
while (-not $haveLock) {
    try {
        New-Item -ItemType File -Path $Lock -ErrorAction Stop | Out-Null
        Set-Content -Path $Lock -Value "enemies capture_world tag=$Tag pid=$PID $(Get-Date -Format o)"
        $haveLock = $true
    } catch {
        if ((Get-Date) -gt $deadline) { Write-Error "capture.lock held too long: $(Get-Content $Lock -ErrorAction SilentlyContinue)"; exit 2 }
        Write-Host "[capture_world] capture.lock held, retrying in 20 s..."
        Start-Sleep -Seconds 20
    }
}
$code = 1
try {
    $gargs = @("--path", $Repo, "--audio-driver", "Dummy", "--rendering-driver", "vulkan",
        "--resolution", "${Width}x${Height}", "--windowed", "--position", "40,40",
        "-s", "res://tests/pve/enemies/capture_world.gd", "--",
        "units=$Units", "tag=$Tag", "width=$Width", "height_px=$Height") + $Extra
    $p = Start-Process -FilePath $Godot -ArgumentList $gargs -NoNewWindow -PassThru -RedirectStandardOutput $Log -RedirectStandardError "$Log.err"
    $null = $p.Handle
    if (-not $p.WaitForExit($TimeoutMinutes * 60 * 1000)) { $p.Kill(); $code = 3 } else { $code = $p.ExitCode }
    Get-Content "$Log.err" -ErrorAction SilentlyContinue | Select-String "SCRIPT ERROR|Parse Error" | Select-Object -First 12 | ForEach-Object { "[stderr] " + $_.Line }
    Get-Content $Log | Select-String "\[capture_world\]|SCRIPT ERROR" | ForEach-Object { $_.Line }
    Write-Host "[capture_world] exit=$code log=$Log out=build/screens/enemies/world/$Tag/"
} finally {
    Remove-Item -Path $Lock -Force -ErrorAction SilentlyContinue
}
exit $code
