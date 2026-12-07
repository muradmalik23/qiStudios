param([int]$WaitMax = 1800)
# Acquire .tools\import.lock, run a Godot --import, release lock.
$root = "C:\Users\Murad\Documents\Projects\qiStudios"
$lock = Join-Path $root ".tools\import.lock"
$godot = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$logdir = Join-Path $root "build\logs\characters"
New-Item -ItemType Directory -Force $logdir | Out-Null
$t0 = Get-Date
while ($true) {
    try { New-Item -ItemType File -Path $lock -ErrorAction Stop | Out-Null; Set-Content $lock "characters $(Get-Date -Format o)"; break }
    catch { if (((Get-Date) - $t0).TotalSeconds -gt $WaitMax) { Write-Output "LOCK TIMEOUT"; exit 2 }; Start-Sleep 15 }
}
try {
    $log = Join-Path $logdir ("import_" + (Get-Date -Format "HHmmss") + ".log")
    & $godot --headless --audio-driver Dummy --path $root --import *> $log
    Write-Output "import exit $LASTEXITCODE log $log"
    Select-String -Path $log -Pattern "ERROR|characters/" | Select-Object -First 30 | ForEach-Object { $_.Line }
} finally {
    Remove-Item $lock -Force -ErrorAction SilentlyContinue
}
