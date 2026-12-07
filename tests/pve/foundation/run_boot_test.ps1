param([string]$Log = "build/logs/foundation/boot_test.log")
# Foundation boot test wrapper: runs boot_test.gd headless and fails on any SCRIPT ERROR / Parse Error.
$ErrorActionPreference = "Continue"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..\..")
Set-Location $root
New-Item -ItemType Directory -Force -Path (Split-Path $Log) | Out-Null
$godot = ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
& $godot --headless --audio-driver Dummy --path . -s res://tests/pve/foundation/boot_test.gd *> $Log
$code = $LASTEXITCODE
$errs = Select-String -Path $Log -Pattern 'SCRIPT ERROR|Parse Error|Failed to load script|Compile Error'
Select-String -Path $Log -Pattern '^(PASS|FAIL|SUMMARY|INFO):' | ForEach-Object { $_.Line }
if ($errs) {
    Write-Output "--- script errors in log ($($errs.Count)) ---"
    $errs | Select-Object -First 40 | ForEach-Object { "L$($_.LineNumber): $($_.Line)" }
}
Write-Output "godot exit=$code script_errors=$(@($errs).Count) log=$Log"
if ($code -ne 0 -or $errs) { exit 1 } else { exit 0 }
