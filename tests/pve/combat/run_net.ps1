<#
.SYNOPSIS
  Combat & Life 2-instance network test (host + 1 client, headless).
  Reuses the Net team's harness tools/run_lan_test.ps1 (unmodified) with a custom match scene
  res://tests/pve/combat/NetCombatTestWorld.tscn (= net/NetTestWorld.tscn + net_combat_driver.gd).
  Copies both instance logs to build/logs/combat/ and fails unless both report PASS lines,
  zero FAIL lines and a RESULT line.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tests/pve/combat/run_net.ps1
#>
param(
	[int]$Timeout = 110
)
$ErrorActionPreference = "Continue"
$repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..\..")).Path
Set-Location $repo
$logDir = Join-Path $repo "build\logs\combat"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$harnessOut = Join-Path $logDir "net_harness_output.txt"

$scene = "res://tests/pve/combat/NetCombatTestWorld.tscn"
$harness = Join-Path $repo "tools\run_lan_test.ps1"
& powershell -NoProfile -ExecutionPolicy Bypass -File $harness -Scene $scene -Timeout $Timeout -Players 2 *> $harnessOut
$harnessCode = $LASTEXITCODE
$hText = Get-Content $harnessOut -Raw
if ($null -eq $hText) { $hText = "" }

$netLogDir = Join-Path $repo "build\logs\net"
$m = [regex]::Matches($hText, "lan_(\d{8}_\d{6})_host\.log")
if ($m.Count -eq 0) {
	Write-Host $hText
	Write-Host "FAIL: could not find harness log names in output ($harnessOut)" -ForegroundColor Red
	exit 1
}
$stamp = $m[0].Groups[1].Value
$allOk = $true
foreach ($role in @("host", "client1")) {
	$src = Join-Path $netLogDir ("lan_{0}_{1}.log" -f $stamp, $role)
	$srcErr = Join-Path $netLogDir ("lan_{0}_{1}.err.log" -f $stamp, $role)
	$dst = Join-Path $logDir ("test_net_combat_{0}.log" -f $role)
	$text = ""
	if (Test-Path $src) { $text += (Get-Content $src -Raw) }
	if (Test-Path $srcErr) { $e = Get-Content $srcErr -Raw; if ($e) { $text += "`n----- stderr -----`n" + $e } }
	if ($null -eq $text) { $text = "" }
	Set-Content -Path $dst -Value $text
	$lines = $text -split "`r?`n"
	$pass = @($lines | Where-Object { $_ -match "^PASS: " })
	$fail = @($lines | Where-Object { $_ -match "^FAIL: " })
	$result = $lines | Where-Object { $_ -match "^RESULT: " } | Select-Object -Last 1
	$errs = @($lines | Where-Object { $_ -match "SCRIPT ERROR|ERROR:" })
	Write-Host ""
	Write-Host ("==== {0} ({1}) ====" -f $role, (Split-Path -Leaf $dst))
	$lines | Where-Object { $_ -match "^(PASS|FAIL|INFO|WARN|RESULT): " } | ForEach-Object {
		if ($_ -match "^FAIL") { Write-Host "  $_" -ForegroundColor Red } else { Write-Host "  $_" }
	}
	if ($errs.Count -gt 0) {
		Write-Host ("  -- {0} error lines (first 12):" -f $errs.Count) -ForegroundColor Yellow
		$errs | Select-Object -First 12 | ForEach-Object { Write-Host "     $_" }
	}
	if ($pass.Count -eq 0 -or $fail.Count -gt 0 -or $null -eq $result) { $allOk = $false }
}
Write-Host ""
Write-Host "Harness exit=$harnessCode (output: $harnessOut)"
if ($allOk) { Write-Host "PASS: test_net_combat (host+client)" -ForegroundColor Green; exit 0 }
Write-Host "FAIL: test_net_combat (host+client)" -ForegroundColor Red
exit 1
