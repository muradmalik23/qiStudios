<#
.SYNOPSIS
  Runs every tests/pve/net/test_*.gd headless, then tools/run_lan_test.ps1 -Scene test (2 players).
  powershell -ExecutionPolicy Bypass -File tests\pve\net\run_all.ps1 [-SkipLan] [-TestTimeout 120]
#>
param(
	[int]$TestTimeout = 120,
	[switch]$SkipLan,
	[int]$LanTimeout = 60
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
Set-Location $root
$exe = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$logDir = Join-Path $root "build\logs\net"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$stamp = Get-Date -Format "yyyyMMdd_HHmmss"

$results = @()
$tests = Get-ChildItem -Path (Join-Path $root "tests\pve\net") -Filter "test_*.gd" | Sort-Object Name
foreach ($t in $tests) {
	$res = "res://tests/pve/net/" + $t.Name
	$base = [IO.Path]::GetFileNameWithoutExtension($t.Name)
	$out = Join-Path $logDir ("{0}_{1}.log" -f $base, $stamp)
	$err = Join-Path $logDir ("{0}_{1}.err.log" -f $base, $stamp)
	Write-Host "== $res"
	$argLine = "--headless --audio-driver Dummy --path `"$root`" -s $res"
	$sw = [Diagnostics.Stopwatch]::StartNew()
	$p = Start-Process -FilePath $exe -ArgumentList $argLine -RedirectStandardOutput $out -RedirectStandardError $err -PassThru -NoNewWindow
	$null = $p.Handle
	$killed = $false
	if (-not $p.WaitForExit($TestTimeout * 1000)) { try { $p.Kill() } catch {}; $killed = $true; $null = $p.WaitForExit(5000) }
	$p.WaitForExit()
	$code = $p.ExitCode
	$text = (Get-Content $out -Raw -ErrorAction SilentlyContinue) + "`n" + (Get-Content $err -Raw -ErrorAction SilentlyContinue)
	$lines = $text -split "`r?`n"
	$lines | Where-Object { $_ -match "^(PASS|FAIL|WARN|INFO):" } | ForEach-Object { Write-Host "   $_" }
	$nerr = @($lines | Where-Object { $_ -match "SCRIPT ERROR|ERROR:" }).Count
	$hasFail = [bool]($lines | Where-Object { $_ -match "^FAIL:" })
	$ok = (-not $killed) -and ($code -eq 0) -and (-not $hasFail)
	$results += [pscustomobject]@{ Test = $t.Name; Result = $(if ($ok) { "PASS" } else { "FAIL" }); Exit = $(if ($killed) { "timeout" } else { "$code" }); Errors = $nerr; Secs = [math]::Round($sw.Elapsed.TotalSeconds, 1); Log = (Split-Path -Leaf $out) }
}

if (-not $SkipLan) {
	Write-Host "== tools/run_lan_test.ps1 -Scene test -Players 2"
	$sw = [Diagnostics.Stopwatch]::StartNew()
	& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "tools\run_lan_test.ps1") -Scene test -Players 2 -Timeout $LanTimeout -Port 0
	$lanCode = $LASTEXITCODE
	$results += [pscustomobject]@{ Test = "run_lan_test -Scene test"; Result = $(if ($lanCode -eq 0) { "PASS" } else { "FAIL" }); Exit = "$lanCode"; Errors = "-"; Secs = [math]::Round($sw.Elapsed.TotalSeconds, 1); Log = "lan_*" }
}

Write-Host ""
Write-Host "Net test summary (logs: $logDir)"
$results | Format-Table -AutoSize | Out-String -Width 300 | Write-Host
$failed = @($results | Where-Object { $_.Result -ne "PASS" }).Count
if ($failed -eq 0 -and $results.Count -gt 0) { Write-Host "PASS: all net tests" -ForegroundColor Green; exit 0 }
Write-Host "FAIL: $failed net test(s) failed" -ForegroundColor Red
exit 1
