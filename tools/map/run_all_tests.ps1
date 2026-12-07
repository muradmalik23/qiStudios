# MAP: run all headless map tests; summary to build/logs/map/tests_summary.txt
$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $root
$godot = Join-Path $root '.tools\godot\Godot_v4.6.3-stable_win64_console.exe'
$logDir = Join-Path $root 'build\logs\map'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$tests = @('test_ground_composer','test_terrain','test_roads','test_buildings','test_lod','test_osm_loader','test_poi','test_osm_interior_align','test_paths')
$summary = @()
foreach ($t in $tests) {
    $log = Join-Path $logDir "alltests_$t.log"
    $sw = [Diagnostics.Stopwatch]::StartNew()
    & $godot --headless --audio-driver Dummy --path $root -s "res://tests/pve/map/$t.gd" *> $log
    $code = $LASTEXITCODE
    $sw.Stop()
    $txt = Get-Content $log -Raw
    $fails = ([regex]::Matches($txt, '(?m)^\s*FAIL')).Count
    $pass = ([regex]::Matches($txt, '(?m)PASS')).Count
    $mapErr = ([regex]::Matches($txt, '(?m)(SCRIPT ERROR|Parse Error|--res://shaders/).*')) | ForEach-Object { $_.Value } | Select-Object -Unique -First 6
    $summary += "$t exit=$code PASS=$pass FAIL=$fails time=$([int]$sw.Elapsed.TotalSeconds)s"
    foreach ($e in $mapErr) { $summary += "    ERR: $e" }
}
$summary | Set-Content (Join-Path $logDir 'tests_summary.txt')
$summary
