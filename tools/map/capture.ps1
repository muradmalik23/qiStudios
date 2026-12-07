<#
.SYNOPSIS
  MAP capture tour (lod worker). Renders views from tools/map/views.json with Vulkan (non-headless).
.EXAMPLE
  powershell -File tools/map/capture.ps1 -Views core -Tag baseline
  powershell -File tools/map/capture.ps1 -Views "03_ground_bell_tower,dorms" -Tag dorms1 -Width 1920 -Height 1080
  powershell -File tools/map/capture.ps1 -Views all -Tag night -Night
  Views: comma list of view names and/or groups (all, core, dorms, landmarks, audit, edges); an audit
  number prefix like "03" also works. Output: build/captures/map/<Tag>/<view>.png, log build/logs/map/.
#>
param(
    [string]$Views = "core",
    [string]$Tag = "default",
    [int]$Width = 1600,
    [int]$Height = 900,
    [switch]$Night,
    [switch]$NoClean,
    [switch]$EngineVerbose,   # pass --verbose to Godot (lists leaked ObjectDB instances at exit)
    [int]$Settle = 18,
    [int]$LockWaitMinutes = 20,
    [int]$TimeoutMinutes = 40
)
$ErrorActionPreference = "Stop"
$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$Godot = Join-Path $Repo ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$Lock = Join-Path $Repo ".tools\capture.lock"
$LogDir = Join-Path $Repo "build\logs\map"
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $Repo "build\captures\map\$Tag") | Out-Null
$Stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$Log = Join-Path $LogDir "capture_${Tag}_$Stamp.log"

# --- atomic lock ---
$deadline = (Get-Date).AddMinutes($LockWaitMinutes)
$haveLock = $false
while (-not $haveLock) {
    try {
        New-Item -ItemType File -Path $Lock -ErrorAction Stop | Out-Null
        Set-Content -Path $Lock -Value "capture.ps1 tag=$Tag pid=$PID $(Get-Date -Format o)"
        $haveLock = $true
    } catch {
        if ((Get-Date) -gt $deadline) {
            $holder = Get-Content $Lock -ErrorAction SilentlyContinue
            Write-Error "capture.lock still held after $LockWaitMinutes min ($holder)"
            exit 2
        }
        Write-Host "[capture.ps1] capture.lock held, retrying in 20 s..."
        Start-Sleep -Seconds 20
    }
}

$code = 1
try {
    $gargs = @(
        "--path", $Repo, "--audio-driver", "Dummy", "--rendering-driver", "vulkan",
        "--resolution", "${Width}x${Height}", "--windowed", "--position", "40,40",
        "-s", "res://tools/map/capture_tour.gd", "--",
        "--views=$Views", "--tag=$Tag", "--settle=$Settle", "--width=$Width", "--height=$Height"
    )
    if ($Night) { $gargs += "--night" }
    if ($NoClean) { $gargs += "--no-clean" }
    if ($EngineVerbose) { $gargs = @("--verbose") + $gargs }
    Write-Host "[capture.ps1] $Godot $($gargs -join ' ')"
    $p = Start-Process -FilePath $Godot -ArgumentList $gargs -NoNewWindow -PassThru `
        -RedirectStandardOutput $Log -RedirectStandardError "$Log.err"
    $null = $p.Handle
    # Watchdog: overall timeout, runaway .err (a teardown error loop once wrote 46 GB), or a process still
    # alive 120 s after "[capture] done:" (teardown hang). Kills the whole tree (console exe + GUI child).
    $deadline = (Get-Date).AddMinutes($TimeoutMinutes)
    $doneAt = $null
    $code = $null
    while (-not $p.WaitForExit(2000)) {
        $why = $null; $kc = 0
        $errLen = (Get-Item "$Log.err" -ErrorAction SilentlyContinue).Length
        if ((Get-Date) -gt $deadline) { $why = "TIMEOUT after $TimeoutMinutes min"; $kc = 3 }
        elseif ($errLen -gt 512MB) { $why = "RUNAWAY stderr ($([int]($errLen / 1MB)) MB)"; $kc = 5 }
        else {
            if ($null -eq $doneAt -and (Select-String -Path $Log -Pattern "^\[capture\] done:" -Quiet -ErrorAction SilentlyContinue)) { $doneAt = Get-Date }
            if ($null -ne $doneAt -and ((Get-Date) - $doneAt).TotalSeconds -gt 120) { $why = "TEARDOWN HANG (>120 s after done)"; $kc = 6 }
        }
        if ($null -ne $why) {
            Write-Host "[capture.ps1] $why, killing pid $($p.Id)"
            & taskkill /T /F /PID $p.Id 2>&1 | Out-Null
            $null = $p.WaitForExit(10000)
            if ($kc -eq 5) {
                # keep the first 4 MB of the runaway log
                $fs = [IO.File]::Open("$Log.err", "Open", "ReadWrite", "ReadWrite"); $fs.SetLength(4MB); $fs.Close()
            }
            $code = $kc
            break
        }
    }
    if ($null -eq $code) { $code = $p.ExitCode }
    Get-Content "$Log.err" -ErrorAction SilentlyContinue | Select-String "SCRIPT ERROR|Parse Error|^ERROR" | Select-Object -First 12 | ForEach-Object { "[stderr] " + $_.Line }
    Get-Content $Log | Select-String "\[capture\]|SCRIPT ERROR|ERROR:" | ForEach-Object { $_.Line }
    Write-Host "[capture.ps1] exit=$code log=$Log  out=build/captures/map/$Tag/"
} finally {
    Remove-Item -Path $Lock -Force -ErrorAction SilentlyContinue
}
exit $code
