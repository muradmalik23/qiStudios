$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $root
$godot = Join-Path $root '.tools\godot\Godot_v4.6.3-stable_win64_console.exe'
New-Item -ItemType Directory -Force build\logs\cinematics | Out-Null
$log = 'build\logs\cinematics\test_witt_actor.log'
cmd /c "`"$godot`" --headless --audio-driver Dummy --path . -s res://tests/pve/cinematics/test_witt_actor.gd > $log 2>&1"
$code = $LASTEXITCODE
Get-Content $log | Select-String -Pattern 'FAIL|PASS|ERROR|SCRIPT ERROR|Parse Error|witt is_glb|pc=|gestures|cinematics' | % { $_.Line }
"EXIT=$code"
