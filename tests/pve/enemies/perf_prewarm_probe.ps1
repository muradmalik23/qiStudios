param([string]$Tag = "enemies_pw", [string]$Extra = "", [int]$LockWaitMinutes = 40)
# Enemies-team wrapper around tools/map/perf_probe.gd (same args as perf_probe.ps1) + optional user arg
# (e.g. --no_enemy_prewarm for the BEFORE run). Holds .tools\capture.lock atomically; releases in finally.
$Repo = "C:\Users\Murad\Documents\Projects\qiStudios"
$Godot = Join-Path $Repo ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$Lock = Join-Path $Repo ".tools\capture.lock"
$LogDir = Join-Path $Repo "build\logs\enemies"
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$Stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$Log = Join-Path $LogDir "perf_${Tag}_$Stamp.log"
$deadline = (Get-Date).AddMinutes($LockWaitMinutes)
$have = $false
while (-not $have) {
    try {
        New-Item -ItemType File -Path $Lock -ErrorAction Stop | Out-Null
        Set-Content -Path $Lock -Value "enemies perf_probe tag=$Tag pid=$PID $(Get-Date -Format o)"
        $have = $true
    } catch {
        if ((Get-Date) -gt $deadline) { Write-Host "lock timeout: $(Get-Content $Lock -ErrorAction SilentlyContinue)"; exit 2 }
        Start-Sleep -Seconds 20
    }
}
$code = 1
try {
    $gargs = @("--path", $Repo, "--audio-driver", "Dummy", "--rendering-driver", "vulkan",
        "--resolution", "1920x1080", "--windowed", "--position", "20,20",
        "-s", "res://tools/map/perf_probe.gd", "--", "--tag=$Tag", "--preset=high", "--frames=300", "--size=1920x1080")
    if ($Extra -ne "") { $gargs += $Extra }
    Write-Host "[enemies perf] $($gargs -join ' ')"
    $p = Start-Process -FilePath $Godot -ArgumentList $gargs -NoNewWindow -PassThru -RedirectStandardOutput $Log -RedirectStandardError "$Log.err"
    $null = $p.Handle
    if (-not $p.WaitForExit(35 * 60 * 1000)) { $p.Kill(); $code = 3 } else { $code = $p.ExitCode }
    Get-Content $Log | Select-String "\[perf\] (hitches|flythrough|world ready)|EnemyPrewarm|SCRIPT ERROR" | ForEach-Object { $_.Line }
    Write-Host "[enemies perf] exit=$code log=$Log"
} finally {
    Remove-Item -Path $Lock -Force -ErrorAction SilentlyContinue
}
exit $code
