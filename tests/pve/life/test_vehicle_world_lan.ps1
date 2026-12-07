# Real-world 2-instance LAN test of the Net.spawn_entity vehicle path.
# Runs tools/run_lan_test.ps1 (Net's harness, real PurdueOneToOneWorld with MATCH_MOUNTS:
# net_mount -> life_mount -> VehicleSpawnDirector) with --veh_trace, then compares the
# VEH_TRACE lines from host and client:
#   - host spawned > 0 director vehicles; client has the same set of live names
#   - every client copy came through Net (net_path=True, not the local fallback spawner)
#   - apply_spawn_data applied exactly once per node (applies=1; duplicate call is ignored)
#   - no SCRIPT ERROR / ERROR lines that mention vehicle scripts
# Usage: powershell -NoProfile -File tests\pve\life\test_vehicle_world_lan.ps1 [-Timeout 75]
param([int]$Timeout = 75)
$ErrorActionPreference = "Continue"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..\..")).Path
Set-Location $root
$logDir = Join-Path $root "build\logs\net"
$lifeDir = Join-Path $root "build\logs\life"
New-Item -ItemType Directory -Force -Path $lifeDir | Out-Null
$before = @(Get-ChildItem -Path $logDir -Filter "lan_*_host.log" -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })

$harness = Join-Path $root "tools\run_lan_test.ps1"
$hout = & powershell -NoProfile -ExecutionPolicy Bypass -File $harness -Players 2 -Port 0 -Timeout $Timeout -ExtraArgs "--veh_trace --no_life_cosmetic" 2>&1
$harnessExit = $LASTEXITCODE
$hout | ForEach-Object { Write-Output "  | $_" }

$hostLog = Get-ChildItem -Path $logDir -Filter "lan_*_host.log" | Where-Object { $before -notcontains $_.FullName } | Sort-Object LastWriteTime | Select-Object -Last 1
if ($null -eq $hostLog) { Write-Output "FAIL: no new host log in $logDir"; exit 1 }
$stamp = $hostLog.Name -replace '^lan_(.*)_host\.log$', '$1'
$clientLog = Join-Path $logDir ("lan_{0}_client1.log" -f $stamp)
$files = @{
	host = @($hostLog.FullName, ($hostLog.FullName -replace '\.log$', '.err.log'))
	client = @($clientLog, ($clientLog -replace '\.log$', '.err.log'))
}

function Read-Lines([string[]]$paths) {
	$all = @()
	foreach ($p in $paths) { if (Test-Path $p) { $all += @(Get-Content $p -ErrorAction SilentlyContinue) } }
	return $all
}

function Live-Set($lines) {
	$live = [ordered]@{}
	foreach ($l in $lines) {
		if ($l -match '^VEH_TRACE (ready|gone) name=(\S+) spec=(\S+) server=(\S+) net_path=(\S+) local_spawner=(\S+) applies=(\d+)') {
			if ($Matches[1] -eq 'ready') {
				$live[$Matches[2]] = [pscustomobject]@{ Name = $Matches[2]; Spec = $Matches[3]; NetPath = $Matches[5]; Local = $Matches[6]; Applies = [int]$Matches[7] }
			} else { $live.Remove($Matches[2]) }
			# Snapshot the peak live set (the host's quit frees everything and replicates
			# the despawns, so "live at quit" is always 0 - compare peaks instead).
			if ($live.Count -gt $script:peak.Count) {
				$script:peak = [ordered]@{}
				foreach ($k in $live.Keys) { $script:peak[$k] = $live[$k] }
			}
		}
	}
	$r = $script:peak
	$script:peak = [ordered]@{}
	return $r
}
$script:peak = [ordered]@{}

$fails = @()
$hostLines = Read-Lines $files.host
$clientLines = Read-Lines $files.client
$hostLive = Live-Set $hostLines
$clientLive = Live-Set $clientLines
$hostReady = @($hostLines | Where-Object { $_ -match '^VEH_TRACE ready' }).Count
$clientReady = @($clientLines | Where-Object { $_ -match '^VEH_TRACE ready' }).Count
Write-Output ""
Write-Output ("host:   ready events={0} peak live={1}" -f $hostReady, $hostLive.Count)
Write-Output ("client: ready events={0} peak live={1}" -f $clientReady, $clientLive.Count)
$hostLive.Values | Select-Object -First 30 | ForEach-Object { Write-Output ("  host   {0,-34} {1,-24} net_path={2} local={3} applies={4}" -f $_.Name, $_.Spec, $_.NetPath, $_.Local, $_.Applies) }
$clientLive.Values | Select-Object -First 30 | ForEach-Object { Write-Output ("  client {0,-34} {1,-24} net_path={2} local={3} applies={4}" -f $_.Name, $_.Spec, $_.NetPath, $_.Local, $_.Applies) }

if ($hostLive.Count -eq 0) { $fails += "host has no live vehicles" }
$missing = @($hostLive.Keys | Where-Object { -not $clientLive.Contains($_) })
$extra = @($clientLive.Keys | Where-Object { -not $hostLive.Contains($_) })
if ($missing.Count -gt 0) { $fails += ("client missing {0}: {1}" -f $missing.Count, ($missing -join ',')) }
if ($extra.Count -gt 0) { $fails += ("client has extra {0}: {1}" -f $extra.Count, ($extra -join ',')) }
$notNet = @($clientLive.Values | Where-Object { $_.NetPath -ne 'True' })
if ($notNet.Count -gt 0) { $fails += ("{0} client vehicles not via Net path" -f $notNet.Count) }
$badApply = @(@($hostLive.Values) + @($clientLive.Values) | Where-Object { $_.Applies -ne 1 })
if ($badApply.Count -gt 0) { $fails += ("{0} nodes with applies != 1" -f $badApply.Count) }
$dupNames = @($hostLines | Where-Object { $_ -match '^VEH_TRACE ready' } | ForEach-Object { ($_ -split ' ')[2] } | Group-Object | Where-Object { $_.Count -gt 1 })
if ($dupNames.Count -gt 0) { $fails += ("host spawned duplicate names: {0}" -f (($dupNames | ForEach-Object { $_.Name }) -join ',')) }
$vehErr = @(@($hostLines) + @($clientLines) | Where-Object { $_ -match 'SCRIPT ERROR|ERROR:' } | Where-Object { $_ -match '(?i)vehicle|VehicleSpawn' })
# Also catch "at:" lines following an error that point into vehicle scripts.
$all = @($hostLines) + @($clientLines)
for ($i = 0; $i -lt $all.Count - 1; $i++) {
	if ($all[$i] -match 'SCRIPT ERROR|ERROR:' -and $all[$i + 1] -match 'entities/vehicles/') { $vehErr += ($all[$i] + ' ' + $all[$i + 1].Trim()) }
}
$vehErr = @($vehErr | Select-Object -Unique)
if ($vehErr.Count -gt 0) { $fails += ("{0} vehicle-related error lines" -f $vehErr.Count); $vehErr | Select-Object -First 10 | ForEach-Object { Write-Output "  ERR $_" } }
$allErr = @($all | Where-Object { $_ -match 'SCRIPT ERROR|ERROR:' }).Count
Write-Output ("harness exit={0}  total error lines (all teams)={1}  logs={2}" -f $harnessExit, $allErr, $stamp)

# Harness verdict is informational: it fails on any non-zero exit (e.g. a client crash at shutdown
# after the host disconnects) and on other teams' errors; the vehicle checks above are the gate.
if ($harnessExit -ne 0) { Write-Output "WARN: harness exit=$harnessExit (see table above; not vehicle-gated)" }
$summary = @("stamp=$stamp harness_exit=$harnessExit host_live=$($hostLive.Count) client_live=$($clientLive.Count) veh_errors=$($vehErr.Count) all_errors=$allErr")
if ($fails.Count -eq 0) {
	Write-Output "VEHICLE WORLD LAN TEST PASS (host=$($hostLive.Count) client=$($clientLive.Count) vehicles, all via Net, applies=1)"
	$summary += "PASS"
	$summary | Set-Content (Join-Path $lifeDir "test_vehicle_world_lan.txt")
	exit 0
}
$fails | ForEach-Object { Write-Output "FAIL: $_" }
$summary += $fails
$summary | Set-Content (Join-Path $lifeDir "test_vehicle_world_lan.txt")
exit 1
