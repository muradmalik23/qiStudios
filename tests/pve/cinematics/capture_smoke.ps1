$root = Resolve-Path (Join-Path $PSScriptRoot '..\..\..')
Set-Location $root
New-Item -ItemType Directory -Force -Path build\logs\cinematics | Out-Null
$godot = '.tools\godot\Godot_v4.6.3-stable_win64_console.exe'
& $godot --headless --audio-driver Dummy --path . -s res://tests/pve/cinematics/capture_smoke.gd *> build\logs\cinematics\capture_smoke.log
$code = $LASTEXITCODE
Get-Content build\logs\cinematics\capture_smoke.log | Where-Object { $_ -match '^(PASS|FAIL|INFO|SHOT|MARK|RESULT)|SCRIPT ERROR|CutsceneDirector' }
Write-Output "EXIT $code"
