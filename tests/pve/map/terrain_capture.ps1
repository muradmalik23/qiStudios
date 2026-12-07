param([string]$Tag = "terrain_solo", [switch]$Night)
# Standalone terrain-only Vulkan capture. Takes .tools\capture.lock atomically, releases in finally.
$ErrorActionPreference = "Stop"
$repo = Resolve-Path "$PSScriptRoot\..\..\.."
Set-Location $repo
$lock = ".tools\capture.lock"
while ($true) {
    try { New-Item -ItemType File -Path $lock -ErrorAction Stop | Out-Null; break }
    catch { Write-Host "capture.lock busy, waiting 30 s"; Start-Sleep -Seconds 30 }
}
try {
    $out = "build/captures/map/$Tag"
    New-Item -ItemType Directory -Force $out | Out-Null
    New-Item -ItemType Directory -Force "build/logs/map" | Out-Null
    $args2 = @("--audio-driver", "Dummy", "--path", ".", "--resolution", "1600x900", "-s", "res://tests/pve/map/terrain_capture.gd", "--", "--out=$out")
    if ($Night) { $args2 += "--night" }
    & ".tools\godot\Godot_v4.6.3-stable_win64_console.exe" @args2 2>&1 | Tee-Object "build/logs/map/terrain_capture_$Tag.log" | Select-String "saved|terrain build|ERROR.*terrain|SCRIPT ERROR" 
}
finally {
    Remove-Item $lock -Force -ErrorAction SilentlyContinue
}
