# 2-process vehicle net-sync test (docs/pve/life/CONTRACT.md §4).
# Launches a headless host + client on 127.0.0.1:24610 running
# res://tests/pve/life/vehicle_net/VehicleNetTest.tscn; exits 0 only if both print PASS and exit 0.
# Usage: powershell -NoProfile -File tests\pve\life\test_vehicle_net_sync.ps1
param([int]$Port = 24610, [int]$TimeoutSec = 90)
$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..\..")
Set-Location $root
$godot = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$logDir = Join-Path $root "build\logs\life"
New-Item -ItemType Directory -Force $logDir | Out-Null
$scene = "res://tests/pve/life/vehicle_net/VehicleNetTest.tscn"
$common = @("--headless", "--audio-driver", "Dummy", "--path", ".", $scene, "--")
$hostLog = Join-Path $logDir "net_host.log"
$clientLog = Join-Path $logDir "net_client.log"

$hostP = Start-Process -FilePath $godot -ArgumentList ($common + @("--role=host", "--port=$Port")) -NoNewWindow -PassThru `
    -RedirectStandardOutput $hostLog -RedirectStandardError "$hostLog.err"
$null = $hostP.Handle  # cache the handle so ExitCode is available after exit (PS 5.1 quirk)
Start-Sleep -Milliseconds 2500
$clientP = Start-Process -FilePath $godot -ArgumentList ($common + @("--role=client", "--port=$Port")) -NoNewWindow -PassThru `
    -RedirectStandardOutput $clientLog -RedirectStandardError "$clientLog.err"
$null = $clientP.Handle

$deadline = (Get-Date).AddSeconds($TimeoutSec)
foreach ($p in @($hostP, $clientP)) {
    $left = [int][Math]::Max(1000, ($deadline - (Get-Date)).TotalMilliseconds)
    if (-not $p.WaitForExit($left)) {
        Write-Output "TIMEOUT: killing pid $($p.Id)"
        try { $p.Kill() } catch {}
    }
}
$hostP.WaitForExit(); $clientP.WaitForExit()

function Show($name, $path) {
    Write-Output "===== $name ====="
    if (Test-Path $path) { Get-Content $path | Where-Object { $_ -match '^(PASS|FAIL|RESULT|\[)' } }
    if (Test-Path "$path.err") {
        Get-Content "$path.err" | Where-Object { $_ -match 'VehicleController|VehicleSpawnerSetup|VehicleNetTest|StandInPlayer' } | Select-Object -First 20
    }
}
Show "HOST" $hostLog
Show "CLIENT" $clientLog
$hostOk = ($hostP.ExitCode -eq 0) -and (Select-String -Path $hostLog -Pattern 'RESULT\[host\]: PASS' -Quiet)
$clientOk = ($clientP.ExitCode -eq 0) -and (Select-String -Path $clientLog -Pattern 'RESULT\[client\]: PASS' -Quiet)
Write-Output "host exit=$($hostP.ExitCode) client exit=$($clientP.ExitCode)"
if ($hostOk -and $clientOk) { Write-Output "NET SYNC TEST: PASS"; exit 0 }
Write-Output "NET SYNC TEST: FAIL"; exit 1
