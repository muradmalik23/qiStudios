param([string]$Script, [string]$Log, [switch]$Check)
# BUS helper: run a Godot script headless with Dummy audio, tee to build/logs/audio/<Log>.
$ErrorActionPreference = "Continue"
Set-Location (Resolve-Path (Join-Path $PSScriptRoot "..\..\.."))
New-Item -ItemType Directory -Force -Path build/logs/audio | Out-Null
$godot = ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$args2 = @("--headless", "--audio-driver", "Dummy", "--path", ".")
if ($Check) { $args2 += "--check-only" }
$args2 += @("-s", $Script)
& $godot @args2 2>&1 | ForEach-Object { "$_" } | Tee-Object -FilePath ("build/logs/audio/" + $Log)
exit $LASTEXITCODE
