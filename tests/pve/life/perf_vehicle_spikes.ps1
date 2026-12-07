param([int]$Timeout = 300, [switch]$SyncBake)
# Life perf probe for parked/drivable vehicles (headless, offline). Log: build/logs/life/perf_vehicle_spikes.log
# Default passes --audio_async_bake so AudioDirector bakes SFX like it does with a real audio device
# (the Dummy driver otherwise bakes synchronously on first play: a headless-only ~1.8 s hitch, Audio-owned).
$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..\..")
$godot = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$logDir = Join-Path $root "build\logs\life"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$log = Join-Path $logDir "perf_vehicle_spikes.log"
$gargs = @("--headless", "--audio-driver", "Dummy", "--path", "`"$root`"", "-s", "res://tests/pve/life/perf_vehicle_spikes.gd")
if (-not $SyncBake) { $gargs += @("--", "--audio_async_bake") }
$p = Start-Process -FilePath $godot -ArgumentList $gargs -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
$null = $p.Handle
if (-not $p.WaitForExit($Timeout * 1000)) { $p.Kill(); Write-Output "SPIKE TIMEOUT" }
Get-Content $log | Select-String "^SPIKE" | ForEach-Object { $_.Line }
Get-Content "$log.err" -ErrorAction SilentlyContinue | Select-String "VehicleController|VehicleSpawnDirector|perf_vehicle_spikes|SCRIPT ERROR" | Select-Object -First 10 | ForEach-Object { $_.Line }
