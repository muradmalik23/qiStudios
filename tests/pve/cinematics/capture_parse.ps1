$ErrorActionPreference = 'Continue'
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..\..')
Set-Location $root
New-Item -ItemType Directory -Force -Path build\logs\cinematics | Out-Null
$godot = '.tools\godot\Godot_v4.6.3-stable_win64_console.exe'
& $godot --headless --audio-driver Dummy --path . --check-only --script res://world/CutsceneDirector.gd *> build\logs\cinematics\parse_director.log
Get-Content build\logs\cinematics\parse_director.log | Select-String -Pattern 'ERROR|error|Parse|WARNING' | Select-Object -First 60
