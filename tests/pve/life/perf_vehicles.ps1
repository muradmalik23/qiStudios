param([int]$Timeout = 240)
# Life perf probe for parked/drivable vehicles (headless, offline). Log: build/logs/life/perf_vehicles.log
$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..\..")
$godot = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$logDir = Join-Path $root "build\logs\life"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$log = Join-Path $logDir "perf_vehicles.log"
$p = Start-Process -FilePath $godot -ArgumentList @("--headless", "--audio-driver", "Dummy", "--path", "`"$root`"", "-s", "res://tests/pve/life/perf_vehicles.gd") -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
$null = $p.Handle
if (-not $p.WaitForExit($Timeout * 1000)) { $p.Kill(); Write-Output "PERF TIMEOUT" }
Get-Content $log | Select-String "^PERF" | ForEach-Object { $_.Line }
Get-Content "$log.err" -ErrorAction SilentlyContinue | Select-String "VehicleController|perf_vehicles" | Select-Object -First 10 | ForEach-Object { $_.Line }
