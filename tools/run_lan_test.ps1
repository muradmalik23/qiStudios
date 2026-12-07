<#
.SYNOPSIS
  BOILER DOWN LAN smoke test: launches a host + (Players-1) clients on 127.0.0.1 and asserts
  they all reach NET_MATCH_READY. Owner: Net team (harness).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools\run_lan_test.ps1 -Scene test
  powershell -ExecutionPolicy Bypass -File tools\run_lan_test.ps1 -Players 3 -Timeout 150
  powershell -ExecutionPolicy Bypass -File tools\run_lan_test.ps1 -Scene test -Windowed
#>
param(
	[string]$Scene = "",          # "" = real match world; "test" = res://net/NetTestWorld.tscn; or any res:// path
	[int]$Timeout = 90,           # --quit_after seconds per instance
	[int]$Players = 2,            # host + (Players-1) clients
	[switch]$Windowed,            # non-headless, side by side 960x540
	[switch]$StrictErrors,        # fail if any SCRIPT ERROR / ERROR: lines are present
	[double]$ClientDelay = 1.5,   # seconds between host start and clients
	[string]$Mode = "",           # optional --mode=
	[string]$ExtraArgs = "",      # extra user args appended to every instance (after --)
	[int]$Port = 24565            # game port; 0 = pick a random free UDP port (parallel-safe); non-default -> --port=N
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$exe = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
if (-not (Test-Path $exe)) { Write-Host "FAIL: Godot console exe not found: $exe" -ForegroundColor Red; exit 1 }
if ($Players -lt 1 -or $Players -gt 5) { Write-Host "FAIL: -Players must be 1..5" -ForegroundColor Red; exit 1 }

$matchScene = ""
if ($Scene -eq "test") { $matchScene = "res://net/NetTestWorld.tscn" }
elseif ($Scene -ne "") { $matchScene = $Scene }

# Use NetBoot.tscn only if Net is not a registered autoload.
$projText = Get-Content (Join-Path $root "project.godot") -Raw
$bootScene = ""
if ($projText -notmatch '(?m)^\s*Net\s*=') { $bootScene = "res://net/NetBoot.tscn" }

function Test-UdpPortFree([int]$p) {
	$u = $null
	try {
		$u = New-Object System.Net.Sockets.UdpClient($p)
		return $true
	} catch {
		return $false
	} finally {
		if ($u) { $u.Close() }
	}
}

if ($Port -eq 0) {
	$rng = New-Object System.Random
	for ($try = 0; $try -lt 50; $try++) {
		# Even ports in 30000..59998 so Port+1 (discovery convention) is also unlikely to clash.
		$cand = 30000 + 2 * $rng.Next(0, 15000)
		if (Test-UdpPortFree $cand) { $Port = $cand; break }
	}
	if ($Port -eq 0) { Write-Host "FAIL: could not find a free UDP port" -ForegroundColor Red; exit 1 }
	Write-Host "Using random free UDP port $Port"
}
if ($Port -lt 1 -or $Port -gt 65535) { Write-Host "FAIL: -Port must be 0 or 1..65535" -ForegroundColor Red; exit 1 }

# Port check.
$busy = $null
try { $busy = Get-NetUDPEndpoint -LocalPort $Port -ErrorAction SilentlyContinue } catch { $busy = $null }
if ($busy) {
	$owners = ($busy | ForEach-Object { $_.OwningProcess } | Sort-Object -Unique) -join ","
	Write-Host "WARN: UDP port $Port already in use (pid $owners). A previous instance (or another team's test) may still be running; the host will likely fail to bind. Use -Port 0 for a random free port." -ForegroundColor Yellow
}

$stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$logDir = Join-Path $root "build\logs\net"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null

function Build-Args([string]$role, [int]$index) {
	$engine = @()
	if (-not $Windowed) { $engine += "--headless" }
	$engine += @("--audio-driver", "Dummy", "--path", "`"$root`"")
	if ($Windowed) {
		$x = ($index % 2) * 960
		$y = [math]::Floor($index / 2) * 560
		$engine += @("--position", "$x,$y", "--resolution", "960x540")
	}
	if ($bootScene -ne "") { $engine += $bootScene }
	$user = @()
	if ($role -eq "host") {
		$user += @("--host", "--name=Host", "--autostart", "--expect=$Players")
	} else {
		$user += @("--join=127.0.0.1", "--name=Client$index")
	}
	$user += @("--skip_intro", "--quit_after=$Timeout")
	if ($matchScene -ne "") { $user += "--match_scene=$matchScene" }
	if ($Mode -ne "") { $user += "--mode=$Mode" }
	if ($Port -ne 24565) { $user += "--port=$Port" }
	if ($ExtraArgs -ne "") { $user += $ExtraArgs }
	return (($engine + @("--") + $user) -join " ")
}

$instances = @()
for ($i = 0; $i -lt $Players; $i++) {
	$role = if ($i -eq 0) { "host" } else { "client$i" }
	$argLine = Build-Args $role $i
	$out = Join-Path $logDir ("lan_{0}_{1}.log" -f $stamp, $role)
	$err = Join-Path $logDir ("lan_{0}_{1}.err.log" -f $stamp, $role)
	Write-Host ("[{0}] {1} {2}" -f $role, (Split-Path -Leaf $exe), $argLine)
	$p = Start-Process -FilePath $exe -ArgumentList $argLine -RedirectStandardOutput $out -RedirectStandardError $err -PassThru -NoNewWindow
	$null = $p.Handle  # cache handle so ExitCode is available later
	$instances += [pscustomobject]@{ Role = $role; Index = $i; Proc = $p; Out = $out; Err = $err; ExitCode = $null; Killed = $false }
	if ($i -eq 0 -and $Players -gt 1) { Start-Sleep -Milliseconds ([int]($ClientDelay * 1000)) }
}

# Wait: quit_after + 30 s hard deadline (measured from now).
$deadline = (Get-Date).AddSeconds($Timeout + 30)
foreach ($inst in $instances) {
	$remaining = [int][math]::Max(0, ($deadline - (Get-Date)).TotalMilliseconds)
	if (-not $inst.Proc.WaitForExit($remaining)) {
		Write-Host ("WARN: {0} still running after hard timeout, killing" -f $inst.Role) -ForegroundColor Yellow
		try { $inst.Proc.Kill() } catch {}
		$inst.Killed = $true
		$null = $inst.Proc.WaitForExit(5000)
	}
	$inst.Proc.WaitForExit()
	$inst.ExitCode = $inst.Proc.ExitCode
}

# Assertions.
$allPass = $true
$rows = @()
$errorLines = @{}
foreach ($inst in $instances) {
	$text = ""
	if (Test-Path $inst.Out) { $text += (Get-Content $inst.Out -Raw -ErrorAction SilentlyContinue) }
	if (Test-Path $inst.Err) { $text += "`n" + (Get-Content $inst.Err -Raw -ErrorAction SilentlyContinue) }
	if ($null -eq $text) { $text = "" }
	$lines = $text -split "`r?`n"
	$checks = [ordered]@{}
	$checks["exit0"] = (-not $inst.Killed) -and ($inst.ExitCode -eq 0)
	$mr = $lines | Where-Object { $_ -match "NET_MATCH_READY" }
	$checks["match_ready(players=$Players)"] = [bool]($mr | Where-Object { $_ -match "players=$Players(\D|$)" })
	if ($inst.Role -eq "host") {
		$checks["NET_ALL_READY"] = [bool]($lines | Where-Object { $_ -match "NET_ALL_READY" })
		$checks["hosting(port=$Port)"] = [bool]($lines | Where-Object { $_ -match "NET_STATE hosting port=$Port(\D|$)" })
	} else {
		$checks["registered"] = [bool]($lines | Where-Object { $_ -match "NET_STATE registered" })
	}
	$errs = @($lines | Where-Object { $_ -match "SCRIPT ERROR|ERROR:" })
	foreach ($e in $errs) {
		$k = $e.Trim()
		if ($errorLines.ContainsKey($k)) { $errorLines[$k] += 1 } else { $errorLines[$k] = 1 }
	}
	if ($StrictErrors) { $checks["no_errors"] = ($errs.Count -eq 0) }
	$pass = -not ($checks.Values -contains $false)
	if (-not $pass) { $allPass = $false }
	$failed = ($checks.GetEnumerator() | Where-Object { -not $_.Value } | ForEach-Object { $_.Key }) -join ", "
	$summary = ($lines | Where-Object { $_ -match "^NET_SUMMARY" } | Select-Object -Last 1)
	$rows += [pscustomobject]@{
		Role = $inst.Role
		Result = $(if ($pass) { "PASS" } else { "FAIL" })
		Exit = $(if ($inst.Killed) { "killed" } else { "$($inst.ExitCode)" })
		Errors = $errs.Count
		Failed = $failed
		Log = (Split-Path -Leaf $inst.Out)
	}
	Write-Host ""
	Write-Host ("---- {0}: key NET_ lines ----" -f $inst.Role)
	$lines | Where-Object { $_ -match "^NET_(STATE|MATCH_LOADING|LEVEL_READY|ALL_READY|MATCH_READY|SUMMARY|TOAST|WARN)" } | Select-Object -First 30 | ForEach-Object { Write-Host "  $_" }
	if ($summary -eq $null) { Write-Host "  (no NET_SUMMARY line)" -ForegroundColor Yellow }
}

if ($errorLines.Count -gt 0) {
	Write-Host ""
	Write-Host ("Top distinct error lines ({0} distinct):" -f $errorLines.Count) -ForegroundColor Yellow
	$errorLines.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 15 | ForEach-Object {
		$t = $_.Key; if ($t.Length -gt 220) { $t = $t.Substring(0, 220) + "..." }
		Write-Host ("  x{0,-4} {1}" -f $_.Value, $t)
	}
	if (-not $StrictErrors) { Write-Host "  (warning only; pass -StrictErrors to fail on these)" }
}

Write-Host ""
Write-Host "Usage: powershell -File tools\run_lan_test.ps1 [-Scene test|res://...] [-Players 2..5] [-Timeout 90] [-Port 0=random] [-Windowed] [-StrictErrors]" -ForegroundColor DarkGray
Write-Host ("LAN test: players={0} scene={1} timeout={2}s port={5} windowed={3} logs={4}" -f $Players, $(if ($matchScene) { $matchScene } else { "<real world>" }), $Timeout, [bool]$Windowed, $logDir, $Port)
$rows | Format-Table -AutoSize | Out-String -Width 300 | Write-Host
if ($allPass) {
	Write-Host "PASS: LAN test ($Players players)" -ForegroundColor Green
	exit 0
} else {
	Write-Host "FAIL: LAN test ($Players players)" -ForegroundColor Red
	exit 1
}
