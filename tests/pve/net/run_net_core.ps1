$ErrorActionPreference = "Continue"
Set-Location (Join-Path $PSScriptRoot "..\..\..")
$godot = ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
New-Item -ItemType Directory -Force -Path build\logs\net | Out-Null
$log = "build\logs\net\test_net_core.log"
& $godot --headless --audio-driver Dummy --path . -s res://tests/pve/net/test_net_core.gd *> $log
$code = $LASTEXITCODE
Get-Content $log | Select-String -Pattern "^(PASS|FAIL|RESULT|INFO|NET_)|ERROR|WARNING" -CaseSensitive:$false
Write-Output "EXIT=$code"
exit $code
