# Traffic frame-spike bench (headless, real world). Report-only by default (exit 0, gate misses printed as WARN).
# Usage: powershell -ExecutionPolicy Bypass -File tests/pve/life/test_traffic_spikes.ps1 [-Strict]
#   -Strict : apply the gates (uncontended max frame <= 3 ms, p99 <= 2 ms) -> FAIL / exit 1. Use on a quiet machine only.
# Not part of tests/pve/life/run_all.ps1. Log: build/logs/life/test_traffic_spikes.log
param([switch]$Strict)
$root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
Set-Location $root
New-Item -ItemType Directory -Force build/logs/life | Out-Null
$log = "build/logs/life/test_traffic_spikes.log"
$gargs = @("--headless", "--audio-driver", "Dummy", "--path", ".", "-s", "res://tests/pve/life/test_traffic_spikes.gd")
if ($Strict) { $gargs += @("--", "--strict") }
& .tools\godot\Godot_v4.6.3-stable_win64_console.exe @gargs *>&1 | ForEach-Object { "$_" } | Set-Content -Encoding utf8 $log
$code = $LASTEXITCODE
Get-Content $log | Where-Object { $_ -match '^(MODE|SPIKE|CANARY|WARN|PASS|FAIL|RESULT)|SCRIPT ERROR' }
"EXIT $code"
exit $code
