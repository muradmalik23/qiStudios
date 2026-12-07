param([string]$Which = "hovde", [string]$Views = "")
# landmarks-b isolated preview capture (holds .tools\capture.lock while rendering)
$ErrorActionPreference = "Stop"
Set-Location (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)))
$lock = ".tools\capture.lock"
New-Item -ItemType Directory -Force build\logs\map | Out-Null
New-Item -ItemType Directory -Force build\captures\map\landmarks | Out-Null
$log = "build\logs\map\landmark_preview_b_$Which.log"
while ($true) {
    try { New-Item -ItemType File -Path $lock -ErrorAction Stop | Out-Null; break }
    catch { Write-Host "lock busy, waiting 30s"; Start-Sleep -Seconds 30 }
}
try {
    $a = @("--rendering-driver", "vulkan", "--audio-driver", "Dummy", "--windowed", "--resolution", "1600x900", "--path", ".", "-s", "res://tests/pve/map/landmark_preview_b.gd", "--", "--which=$Which")
    if ($Views -ne "") { $a += "--views=$Views" }
    $ErrorActionPreference = "Continue"
    cmd /c ".tools\godot\Godot_v4.6.3-stable_win64_console.exe $($a -join ' ') > $log 2>&1"
    Write-Host "exit $LASTEXITCODE"
} finally {
    Remove-Item $lock -Force -ErrorAction SilentlyContinue
}
Get-Content $log | Select-String -Pattern "preview_b|ERROR|SCRIPT|Parse|error" | Select-Object -First 60 | ForEach-Object { $_.Line }
