$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $root
$godot = Join-Path $root '.tools\godot\Godot_v4.6.3-stable_win64_console.exe'
New-Item -ItemType Directory -Force build\logs\cinematics, build\captures\cinematics | Out-Null
$lock = Join-Path $root '.tools\capture.lock'
$got = $false
for ($i = 0; $i -lt 40 -and -not $got; $i++) {
    try { New-Item -ItemType File -Path $lock -ErrorAction Stop | Out-Null; $got = $true }
    catch { Write-Output "capture.lock busy, retry in 30s"; Start-Sleep -Seconds 30 }
}
if (-not $got) { Write-Output "NO_LOCK"; exit 2 }
try {
    $log = 'build\logs\cinematics\capture_witt.log'
    cmd /c "`"$godot`" --audio-driver Dummy --resolution 1280x720 --path . -s res://tools/cinematics/capture_witt.gd > $log 2>&1"
    "EXIT=$LASTEXITCODE"
    Get-Content $log | Select-String -Pattern 'CAPTURE|head=|cinematics/|WittActor|SquadStandIn' | % { $_.Line }
} finally {
    Remove-Item $lock -Force -ErrorAction SilentlyContinue
}
