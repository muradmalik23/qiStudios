param([int]$QuitAfter = 600, [int]$LockWaitMinutes = 30)
$ErrorActionPreference = "Stop"
$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..\..")).Path
$Godot = Join-Path $Repo ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$Lock = Join-Path $Repo ".tools\capture.lock"
$Stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$Log = Join-Path $Repo "build\logs\match\realcap_$Stamp.log"
$deadline = (Get-Date).AddMinutes($LockWaitMinutes)
$have = $false
while (-not $have) {
    try { New-Item -ItemType File -Path $Lock -ErrorAction Stop | Out-Null; Set-Content $Lock "match realcap pid=$PID $(Get-Date -Format o)"; $have = $true }
    catch { if ((Get-Date) -gt $deadline) { Write-Host "lock held: $(Get-Content $Lock -ErrorAction SilentlyContinue)"; exit 2 }; Start-Sleep 20 }
}
try {
    $gargs = @("--path", $Repo, "--audio-driver", "Dummy", "--rendering-driver", "vulkan", "--resolution", "1600x900", "--windowed", "--position", "40,40",
        "--", "--host", "--name=Host", "--autostart", "--expect=1", "--skip_intro", "--quit_after=$QuitAfter", "--mode=short", "--seed=7",
        "--match_debug", "--match_autoplay", "--match_capture=build/logs/match")
    $p = Start-Process -FilePath $Godot -ArgumentList $gargs -NoNewWindow -PassThru -RedirectStandardOutput $Log -RedirectStandardError "$Log.err"
    $null = $p.Handle
    if (-not $p.WaitForExit(($QuitAfter + 300) * 1000)) { $p.Kill(); Write-Host "TIMEOUT" }
    Write-Host "exit=$($p.ExitCode) log=$Log"
    Get-Content $Log | Select-String "\[Match\] (capture|travel)" | % { $_.Line }
} finally { Remove-Item $Lock -Force -ErrorAction SilentlyContinue }
