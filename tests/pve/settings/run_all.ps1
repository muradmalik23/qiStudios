# Runs every tests/pve/settings/test_*.gd headless and summarises.
# Usage: powershell -ExecutionPolicy Bypass -File tests\pve\settings\run_all.ps1 [-Filter persistence] [-TimeoutSec 180]
# Logs: build/logs/settings/<test>.log. Exit code 1 on any FAIL:, nonzero exit, timeout, or SCRIPT ERROR/ERROR: lines
# that are unattributed or name settings-stack files. Errors naming only other teams' res:// files are WARN (fail with -StrictForeign).
# Known-unrelated engine/other-team error lines can be allow-listed (one regex per line) in
# tests/pve/settings/helpers/error_allowlist.txt.
param(
	[string]$Filter = "",
	[int]$TimeoutSec = 180,
	[switch]$StrictForeign
)
# Files whose errors always fail the run (the settings stack).
$ownedPrefixes = @("res://autoload/Settings.gd", "res://ui/settings/", "res://tests/pve/settings/", "res://core/InputBootstrap.gd")
$ErrorActionPreference = "Continue"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..\..")).Path
$godot = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$logDir = Join-Path $root "build\logs\settings"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$allowFile = Join-Path $PSScriptRoot "helpers\error_allowlist.txt"
$allow = @()
if (Test-Path $allowFile) {
	$allow = Get-Content $allowFile | Where-Object { $_.Trim() -ne "" -and -not $_.StartsWith("#") }
}

$tests = Get-ChildItem -Path $PSScriptRoot -Filter "test_*.gd" | Sort-Object Name
if ($Filter -ne "") { $tests = $tests | Where-Object { $_.BaseName -like "*$Filter*" } }

$results = @()
$anyFail = $false
foreach ($t in $tests) {
	$name = $t.BaseName
	$log = Join-Path $logDir "$name.log"
	$errLog = Join-Path $logDir "$name.stderr.log"
	$res = "res://tests/pve/settings/$($t.Name)"
	Write-Host "== $name" -ForegroundColor Cyan
	$p = Start-Process -FilePath $godot -ArgumentList @("--headless", "--audio-driver", "Dummy", "--path", "`"$root`"", "-s", $res) `
		-NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError $errLog
	$null = $p.Handle  # cache handle so ExitCode is available after exit
	$timedOut = -not $p.WaitForExit($TimeoutSec * 1000)
	if ($timedOut) {
		try { $p.Kill() } catch {}
		try { $null = $p.WaitForExit(10000) } catch {}
		Start-Sleep -Milliseconds 500  # let the redirected log handles close
		$exit = -999
	} else {
		$p.WaitForExit()
		$exit = $p.ExitCode
	}
	# Merge stderr into the main log for one-file reading.
	if (Test-Path $errLog) {
		Add-Content -Path $log -Value "`n----- stderr -----"
		Get-Content $errLog | Add-Content -Path $log
		Remove-Item $errLog -ErrorAction SilentlyContinue
	}
	$lines = Get-Content $log
	$pass = @($lines | Where-Object { $_ -match "^PASS:" }).Count
	$fails = @($lines | Where-Object { $_ -match "^FAIL:" })
	$infos = @($lines | Where-Object { $_ -match "^INFO:" })
	# Error lines; allow-list regexes match against "<error line> <next line>" so the engine's
	# "   at: GDScript::reload (res://autoload/Net.gd:12)" context line can be used to attribute it.
	$errs = @()
	$foreign = @()
	$allowed = 0
	for ($i = 0; $i -lt $lines.Count; $i++) {
		$l = $lines[$i]
		if ($l -notmatch "SCRIPT ERROR|^\s*ERROR:") { continue }
		$ctx = $l
		if ($i + 1 -lt $lines.Count) { $ctx = "$l $($lines[$i + 1])" }
		$hit = $false
		foreach ($a in $allow) { if ($ctx -match $a) { $hit = $true; break } }
		if ($hit) { $allowed++; continue }
		# Attribute by res:// path: errors that only mention files outside the settings stack
		# (other teams mid-edit) are WARNINGS unless -StrictForeign. Unattributed engine errors
		# (no res:// path, e.g. ConfigFile/AudioServer complaints raised by Settings) always fail.
		$paths = @([regex]::Matches($ctx, "res://[^\s\)`"':]+") | ForEach-Object { $_.Value })
		$ours = @($paths | Where-Object { $p2 = $_; @($ownedPrefixes | Where-Object { $p2.StartsWith($_) }).Count -gt 0 })
		if (-not $StrictForeign -and $paths.Count -gt 0 -and $ours.Count -eq 0) { $foreign += $l } else { $errs += $l }
	}
	if ($allowed -gt 0) { Write-Host "  ($allowed allow-listed error lines; see helpers\error_allowlist.txt)" -ForegroundColor DarkYellow }
	if ($foreign.Count -gt 0) {
		Write-Host "  WARN: $($foreign.Count) error lines from non-settings files (other teams); use -StrictForeign to fail on them:" -ForegroundColor DarkYellow
		$foreign | Select-Object -First 3 | ForEach-Object { Write-Host "    $_" -ForegroundColor DarkYellow }
	}
	$ok = (-not $timedOut) -and ($exit -eq 0) -and ($fails.Count -eq 0) -and ($errs.Count -eq 0)
	if (-not $ok) { $anyFail = $true }
	foreach ($f in $fails) { Write-Host "  $f" -ForegroundColor Red }
	foreach ($e in $errs) { Write-Host "  $e" -ForegroundColor Red }
	foreach ($i in $infos) { Write-Host "  $i" -ForegroundColor DarkGray }
	$status = if ($timedOut) { "TIMEOUT" } elseif ($ok) { "OK" } else { "FAILED" }
	$color = if ($ok) { "Green" } else { "Red" }
	Write-Host ("  {0}: pass={1} fail={2} errors={3} exit={4}  log={5}" -f $status, $pass, $fails.Count, $errs.Count, $exit, $log) -ForegroundColor $color
	$results += [pscustomobject]@{ Test = $name; Status = $status; Pass = $pass; Fail = $fails.Count; Errors = $errs.Count; Exit = $exit }
}

Write-Host ""
Write-Host "===== Settings test summary =====" -ForegroundColor Cyan
$results | Format-Table -AutoSize | Out-String | Write-Host
if ($tests.Count -eq 0) { Write-Host "No tests matched." -ForegroundColor Yellow; exit 1 }
if ($anyFail) { Write-Host "SETTINGS TESTS FAILED" -ForegroundColor Red; exit 1 }
Write-Host "ALL SETTINGS TESTS PASSED" -ForegroundColor Green
exit 0
