$ErrorActionPreference = "Continue"
$root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)))
Set-Location $root
New-Item -ItemType Directory -Force build/logs/net | Out-Null
$godot = ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
& $godot --headless --audio-driver Dummy --path . --check-only -s res://autoload/LanDiscovery.gd *> build/logs/net/discovery_check_lan.log
"check LanDiscovery exit=$LASTEXITCODE"
& $godot --headless --audio-driver Dummy --path . --check-only -s res://tests/pve/net/test_discovery.gd *> build/logs/net/discovery_check_test.log
"check test exit=$LASTEXITCODE"
& $godot --headless --audio-driver Dummy --path . -s res://tests/pve/net/test_discovery.gd *> build/logs/net/test_discovery.log
"test exit=$LASTEXITCODE"
