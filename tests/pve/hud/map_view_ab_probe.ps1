<#
.SYNOPSIS
  MAP perf probe (lod worker). Vulkan, non-headless, takes .tools\capture.lock.
.EXAMPLE
  powershell -File tools/map/perf_probe.ps1 -Tag rc1_1080 -Width 1920 -Height 1080
  powershell -File tools/map/perf_probe.ps1 -Tag rc1_1440 -Width 2560 -Height 1440 -NoFly
  Output: build/logs/map/perf_<Tag>.json and .txt
#>
param(
    [string]$Tag = "default",
    [int]$Width = 1920,
    [int]$Height = 1080,
    [string]$Preset = "high",
    [string]$Views = "",
    [int]$Frames = 300,
    [switch]$NoFly,
    [switch]$Attrib,
    [switch]$NoGameplay,
    [switch]$HudAB,
    [int]$LockWaitMinutes = 20,
    [int]$TimeoutMinutes = 30
)
$ErrorActionPreference = "Stop"
$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..\..")).Path
$Godot = Join-Path $Repo ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$Lock = Join-Path $Repo ".tools\capture.lock"
$LogDir = Join-Path $Repo "build\logs\hud"
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$Stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$Log = Join-Path $LogDir "perf_${Tag}_$Stamp.log"

$deadline = (Get-Date).AddMinutes($LockWaitMinutes)
$haveLock = $false
while (-not $haveLock) {
    try {
        New-Item -ItemType File -Path $Lock -ErrorAction Stop | Out-Null
        Set-Content -Path $Lock -Value "perf_probe.ps1 tag=$Tag pid=$PID $(Get-Date -Format o)"
        $haveLock = $true
    } catch {
        if ((Get-Date) -gt $deadline) {
            $holder = Get-Content $Lock -ErrorAction SilentlyContinue
            Write-Error "capture.lock still held after $LockWaitMinutes min ($holder)"
            exit 2
        }
        Write-Host "[perf_probe.ps1] capture.lock held, retrying in 20 s..."
        Start-Sleep -Seconds 20
    }
}

$code = 1
try {
    $gargs = @(
        "--path", $Repo, "--audio-driver", "Dummy", "--rendering-driver", "vulkan",
        "--resolution", "${Width}x${Height}", "--windowed", "--position", "20,20",
        "-s", "res://tests/pve/hud/map_view_ab_probe.gd", "--",
        "--tag=$Tag", "--preset=$Preset", "--frames=$Frames"
    )
    if ($Views -ne "") { $gargs += "--views=$Views" }
    if ($NoFly) { $gargs += "--no-fly" }
    if ($Attrib) { $gargs += "--attrib" }
    if ($NoGameplay) { $gargs += "--no-gameplay" }
    if ($HudAB) { $gargs += "--hud-ab" }
    $gargs += "--size=${Width}x${Height}"
    Write-Host "[perf_probe.ps1] $Godot $($gargs -join ' ')"
    $p = Start-Process -FilePath $Godot -ArgumentList $gargs -NoNewWindow -PassThru `
        -RedirectStandardOutput $Log -RedirectStandardError "$Log.err"
    $null = $p.Handle
    if (-not $p.WaitForExit($TimeoutMinutes * 60 * 1000)) {
        Write-Host "[perf_probe.ps1] TIMEOUT after $TimeoutMinutes min, killing"
        $p.Kill()
        $code = 3
    } else {
        $code = $p.ExitCode
    }
    Get-Content "$Log.err" -ErrorAction SilentlyContinue | Select-String "SCRIPT ERROR|Parse Error" | Select-Object -First 12 | ForEach-Object { "[stderr] " + $_.Line }
    Get-Content $Log | Select-String "\[perf\]|SCRIPT ERROR" | ForEach-Object { $_.Line }
    Write-Host "[perf_probe.ps1] exit=$code log=$Log json=build/logs/hud/perf_$Tag.json"
} finally {
    Remove-Item -Path $Lock -Force -ErrorAction SilentlyContinue
}
exit $code
