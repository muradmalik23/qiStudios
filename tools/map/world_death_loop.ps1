param([int]$Runs = 10, [string]$Tag = "wd", [int]$TimeoutSec = 300)
# Map: teardown soak for tests/pve/combat/test_world_death.gd (offline world boot -> queue_free -> quit).
$ErrorActionPreference = "Continue"
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $root
$godot = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$dir = Join-Path $root "build\logs\map\worlddeath_$Tag"
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$sig = "signal 11|CrashHandlerException|Program crashed|0xC0000005|Access violation"
$bad = 0
$lines = @()
for ($i = 1; $i -le $Runs; $i++) {
	$out = Join-Path $dir "run$i.log"
	$p = Start-Process -FilePath $godot -ArgumentList @("--headless", "--audio-driver", "Dummy", "--path", ".", "-s", "res://tests/pve/combat/test_world_death.gd") -RedirectStandardOutput $out -RedirectStandardError "$out.err" -NoNewWindow -PassThru
	$null = $p.Handle
	if (-not $p.WaitForExit($TimeoutSec * 1000)) { & taskkill /T /F /PID $p.Id | Out-Null; $code = "TIMEOUT" } else { $code = $p.ExitCode }
	$txt = (Get-Content $out -Raw -ErrorAction SilentlyContinue) + (Get-Content "$out.err" -Raw -ErrorAction SilentlyContinue)
	$crash = [bool]($txt -match $sig)
	$sum = ([regex]::Match([string]$txt, "SUMMARY: [^\r\n]*")).Value
	if ($crash -or "$code" -ne "0") { $bad++ }
	$l = "run {0,2}: exit={1} crash={2} [{3}]" -f $i, $code, $crash, $sum
	$lines += $l; Write-Output $l
}
$fin = "world_death_loop tag=$Tag runs=$Runs bad=$bad"
$lines += $fin; Write-Output $fin
$lines | Set-Content (Join-Path $dir "summary.txt")
