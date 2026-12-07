# Crowd CPU budget probe (headless, real world). Usage: powershell -File tests/pve/life/perf_crowd.ps1 [-Tag before|after]
param([string]$Tag = "run")
Set-Location (Join-Path $PSScriptRoot "..\..\..")
New-Item -ItemType Directory -Force build/logs/life | Out-Null
$log = "build/logs/life/perf_crowd_$Tag.log"
& .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/life/perf_crowd.gd *>&1 | ForEach-Object { "$_" } | Set-Content -Encoding utf8 $log
$code = $LASTEXITCODE
Get-Content $log | Where-Object { $_ -match '^(PERF|PASS|FAIL|RESULT|SPIKES|SUMMARY|INFO)|^  |SCRIPT ERROR' }
"EXIT $code  (log: $log)"
exit $code
