$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$godot = '.tools\godot\Godot_v4.6.3-stable_win64_console.exe'
New-Item -ItemType Directory -Force build/logs/audio | Out-Null
$sw = [Diagnostics.Stopwatch]::StartNew()
& $godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_sfx_variants.gd *> build/logs/audio/test_sfx_variants.log
$code = $LASTEXITCODE
"exit=$code wall=$([int]$sw.Elapsed.TotalSeconds)s" | Add-Content build/logs/audio/test_sfx_variants.log
"exit=$code"
