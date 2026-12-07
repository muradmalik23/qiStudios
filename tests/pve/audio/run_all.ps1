# Runs every tests/pve/audio/test_*.gd headless and prints a summary table.
# Usage: powershell -ExecutionPolicy Bypass -File tests/pve/audio/run_all.ps1 [-Only test_a,test_b] [-TimeoutSec 600]
param(
	[string[]]$Only = @(),
	[int]$TimeoutSec = 600
)
$ErrorActionPreference = "Continue"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..\..")
Set-Location $root
$godot = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$logDir = Join-Path $root "build\logs\audio"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$summaryLog = Join-Path $logDir "run_all.log"

$tests = Get-ChildItem (Join-Path $root "tests\pve\audio") -Filter "test_*.gd" | Sort-Object Name
$Only = @($Only | ForEach-Object { $_ -split "," } | Where-Object { $_ -ne "" })
if ($Only.Count -gt 0) { $tests = $tests | Where-Object { $Only -contains $_.BaseName } }

$rows = @()
foreach ($t in $tests) {
	$name = $t.BaseName
	$log = Join-Path $logDir "$name.log"
	$sw = [Diagnostics.Stopwatch]::StartNew()
	$p = Start-Process -FilePath $godot -ArgumentList @("--headless", "--audio-driver", "Dummy", "--path", ".", "-s", "res://tests/pve/audio/$($t.Name)") `
		-NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
	$null = $p.Handle   # cache the handle so ExitCode is available with -NoNewWindow/redirects
	$timedOut = $false
	if (-not $p.WaitForExit($TimeoutSec * 1000)) { $timedOut = $true; try { $p.Kill() } catch {} }
	$p.WaitForExit()
	$code = if ($timedOut) { 124 } else { $p.ExitCode }
	$sw.Stop()
	$text = ""
	if (Test-Path $log) { $text = Get-Content $log -Raw }
	if (Test-Path "$log.err") { $err = Get-Content "$log.err" -Raw; if ($err) { $text += "`n" + $err; Add-Content $log $err }; Remove-Item "$log.err" -ErrorAction SilentlyContinue }
	$pass = 0; $fail = 0
	$m = [regex]::Matches($text, "\((\d+) checks? passed, (\d+) failed\)")
	if ($m.Count -gt 0) {
		foreach ($x in $m) { $pass += [int]$x.Groups[1].Value; $fail += [int]$x.Groups[2].Value }
	} else {
		$m2 = [regex]::Matches($text, "(\d+) passed, (\d+) failed")
		if ($m2.Count -gt 0) {
			$x = $m2[$m2.Count - 1]; $pass = [int]$x.Groups[1].Value; $fail = [int]$x.Groups[2].Value
		} else {
			$pass = ([regex]::Matches($text, "(?m)^\s*PASS")).Count
			$fail = ([regex]::Matches($text, "(?m)^\s*FAIL")).Count
		}
	}
	$scriptErr = ([regex]::Matches($text, "(?m)^(SCRIPT ERROR|ERROR: .*Parse Error|Parse Error)")).Count
	$ok = ($code -eq 0 -and $fail -eq 0 -and $scriptErr -eq 0)
	$rows += [pscustomobject]@{ Test = $name; Pass = $pass; Fail = $fail; ScriptErr = $scriptErr; Exit = $code; Sec = [math]::Round($sw.Elapsed.TotalSeconds, 1); Result = $(if ($ok) { "OK" } else { "FAILED" }) }
	Write-Host ("{0,-34} pass={1,-4} fail={2,-3} exit={3,-4} {4}s {5}" -f $name, $pass, $fail, $code, [math]::Round($sw.Elapsed.TotalSeconds, 1), $(if ($ok) { "OK" } else { "FAILED" }))
}
$table = $rows | Format-Table -AutoSize | Out-String
$bad = @($rows | Where-Object { $_.Result -ne "OK" }).Count
$footer = "Total: $($rows.Count) tests, $bad failed. $(Get-Date -Format s)"
$table + "`n" + $footer | Set-Content -Path $summaryLog -Encoding UTF8
Write-Host $table
Write-Host $footer
if ($bad -gt 0) { exit 1 } else { exit 0 }
