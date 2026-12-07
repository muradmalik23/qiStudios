# Characters integration helper: runs the frontend tests that matter for PlayerCard (test_lobby, test_frontend) headless.
# Usage: powershell -ExecutionPolicy Bypass -File tests/pve/characters/run_lan_frontend_baseline.ps1 [-Tag baseline]
param([string]$Tag = "run")
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..\..")).Path
Set-Location $root
$godot = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$logDir = Join-Path $root "build\logs\characters"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$tot = 0
foreach ($t in @("test_lobby", "test_frontend")) {
    $log = Join-Path $logDir ("fe_" + $Tag + "_" + $t + ".log")
    & $godot --headless --audio-driver Dummy --path . -s ("res://tests/pve/frontend/" + $t + ".gd") *> $log
    $code = $LASTEXITCODE
    $p = (Select-String -Path $log -Pattern "^PASS" | Measure-Object).Count
    $f = (Select-String -Path $log -Pattern "^FAIL" | Measure-Object).Count
    $e = (Select-String -Path $log -Pattern "SCRIPT ERROR" | Measure-Object).Count
    Write-Output ("{0}: exit={1} PASS={2} FAIL={3} SCRIPT_ERRORS={4}" -f $t, $code, $p, $f, $e)
    Select-String -Path $log -Pattern "^FAIL" | ForEach-Object { Write-Output ("   " + $_.Line) }
    if ($code -ne 0 -or $f -gt 0) { $tot++ }
}
Write-Output ("FRONTEND FAILURES: " + $tot)
exit $tot
