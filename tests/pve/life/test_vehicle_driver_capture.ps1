## Vulkan capture of a seated driver per vehicle type, under .tools\capture.lock.
## Usage: powershell -NoProfile -File tests\pve\life\test_vehicle_driver_capture.ps1 [-Type scooter|gator|interceptor|bms]
param([string]$Type = "")
$ErrorActionPreference = "Continue"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..\..")).Path
Set-Location $root
$lock = Join-Path $root ".tools\capture.lock"
$godot = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$logDir = Join-Path $root "build\logs\life"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$got = $false
for ($i = 0; $i -lt 60 -and -not $got; $i++) {
	try { New-Item -ItemType File -Path $lock -ErrorAction Stop | Out-Null; $got = $true }
	catch { Start-Sleep -Seconds 20 }
}
if (-not $got) { Write-Output "CAPTURE FAIL: capture.lock busy"; exit 2 }
try {
	$log = Join-Path $logDir "test_vehicle_driver_capture.log"
	$argsList = @("--audio-driver", "Dummy", "--path", ".", "--resolution", "1280x720", "-s", "res://tests/pve/life/test_vehicle_driver_capture.gd", "--")
	if ($Type -ne "") { $argsList += "type=$Type" }
	$p = Start-Process -FilePath $godot -ArgumentList $argsList -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
	$null = $p.Handle
	if (-not $p.WaitForExit(240000)) { $p.Kill(); Write-Output "CAPTURE FAIL: timeout" }
	Select-String -Path $log, "$log.err" -Pattern "CAPTURE|SCRIPT ERROR|Parse Error|ERROR:" | Select-Object -First 40 | ForEach-Object { $_.Line }
	Write-Output "exit=$($p.ExitCode)"
}
finally {
	Remove-Item -Force $lock -ErrorAction SilentlyContinue
}
