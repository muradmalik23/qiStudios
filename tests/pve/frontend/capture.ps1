param(
	[string]$Scene = "res://ui/frontend/FrontEnd.tscn",
	[string]$Name = "frontend",
	[string]$Demo = "",
	[string]$Size = "1920x1080",
	[int]$Frames = 50
)
# Captures a Vulkan screenshot of a front-end scene under .tools\capture.lock.
# Output: build/logs/frontend/shots/<Name>_<Size>.png
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
Set-Location $root
$godot = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$lock = Join-Path $root ".tools\capture.lock"
$shots = Join-Path $root "build\logs\frontend\shots"
New-Item -ItemType Directory -Force -Path $shots | Out-Null
$out = (Join-Path $shots ("{0}_{1}.png" -f $Name, $Size)).Replace("\", "/")
$log = Join-Path $root ("build\logs\frontend\capture_{0}_{1}.log" -f $Name, $Size)

$got = $false
for ($i = 0; $i -lt 40 -and -not $got; $i++) {
	try { New-Item -ItemType File -Path $lock -ErrorAction Stop | Out-Null; $got = $true }
	catch { Start-Sleep -Seconds 15 }
}
if (-not $got) { Write-Output "FAIL: could not acquire capture.lock"; exit 2 }
try {
	$gargs = @("--audio-driver", "Dummy", "--path", $root, "--resolution", $Size, "--position", "40,40",
		"-s", "res://tests/pve/frontend/capture.gd", "--",
		"--scene=$Scene", "--out=$out", "--frames=$Frames", "--size=$Size")
	if ($Demo -ne "") { $gargs += "--demo=$Demo" }
	$p = Start-Process -FilePath $godot -ArgumentList $gargs -NoNewWindow -PassThru -Wait `
		-RedirectStandardOutput $log -RedirectStandardError "$log.err"
	Get-Content $log | Select-String -Pattern "CAPTURE|PASS|FAIL|ERROR|SCRIPT ERROR|Parse Error" | ForEach-Object { $_.Line }
	Get-Content "$log.err" -ErrorAction SilentlyContinue | Select-String -Pattern "ERROR|Parse Error" | Select-Object -First 20 | ForEach-Object { $_.Line }
	Write-Output "SHOT $out exit=$($p.ExitCode)"
}
finally {
	Remove-Item -Force $lock -ErrorAction SilentlyContinue
}
