<#
.SYNOPSIS
  MAP: 2-instance LAN exit loop (test_lobby --net_start_host / --net_ready_joiner), counts exit codes and
  crash signatures on both sides. Repro for docs/pve/requests/frontend_to_map_chunkstreamer_exit_crash.md.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools/map/lan_exit_loop.ps1 -Runs 20 -Tag p0fix
  Logs: build/logs/map/lanloop_<tag>/run<N>_{host,join}.log(.err); summary printed + summary.txt.
#>
param(
    [int]$Runs = 20,
    [string]$Tag = "default",
    [int]$Port = 24611,
    [int]$TimeoutSec = 240
)
$ErrorActionPreference = "Stop"
$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$Godot = Join-Path $Repo ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$Dir = Join-Path $Repo "build\logs\map\lanloop_$Tag"
New-Item -ItemType Directory -Force -Path $Dir | Out-Null
$sig = "signal 11|CrashHandlerException|Program crashed|0xC0000005"
$rows = @()
for ($i = 1; $i -le $Runs; $i++) {
    $common = @("--headless", "--audio-driver", "Dummy", "--path", $Repo, "-s", "res://tests/pve/frontend/test_lobby.gd", "--")
    $hl = Join-Path $Dir "run${i}_host.log"
    $jl = Join-Path $Dir "run${i}_join.log"
    $h = Start-Process -FilePath $Godot -ArgumentList ($common + @("--host", "--port=$Port", "--name=HostA", "--net_start_host")) -NoNewWindow -PassThru `
        -RedirectStandardOutput $hl -RedirectStandardError "$hl.err"
    $null = $h.Handle
    Start-Sleep -Milliseconds 1500
    $j = Start-Process -FilePath $Godot -ArgumentList ($common + @("--join=127.0.0.1", "--port=$Port", "--name=JoinB", "--net_ready_joiner")) -NoNewWindow -PassThru `
        -RedirectStandardOutput $jl -RedirectStandardError "$jl.err"
    $null = $j.Handle
    $hc = "T"; $jc = "T"
    if ($j.WaitForExit($TimeoutSec * 1000)) { $jc = $j.ExitCode } else { $j.Kill() }
    if ($h.WaitForExit(60 * 1000)) { $hc = $h.ExitCode } else { $h.Kill() }
    $hcrash = [bool](Select-String -Path $hl, "$hl.err" -Pattern $sig -Quiet)
    $jcrash = [bool](Select-String -Path $jl, "$jl.err" -Pattern $sig -Quiet)
    $jres = (Select-String -Path $jl -Pattern "JOINER_RESULT \w+" | Select-Object -Last 1).Matches.Value
    $hres = (Select-String -Path $hl -Pattern "HOST_RESULT \w+" | Select-Object -Last 1).Matches.Value
    $line = "run {0,2}: host exit={1} crash={2} [{3}]  join exit={4} crash={5} [{6}]" -f $i, $hc, $hcrash, $hres, $jc, $jcrash, $jres
    Write-Host $line
    $rows += [pscustomobject]@{ run = $i; host = $hc; hcrash = $hcrash; join = $jc; jcrash = $jcrash; line = $line }
    Start-Sleep -Milliseconds 500
}
$crashes = @($rows | Where-Object { $_.hcrash -or $_.jcrash -or ($_.host -ne 0) -or ($_.join -ne 0) }).Count
$sum = "lan_exit_loop tag=$Tag runs=$Runs bad=$crashes (crash signature or nonzero exit)"
Write-Host $sum
(($rows | ForEach-Object { $_.line }) + $sum) | Set-Content (Join-Path $Dir "summary.txt")
if ($crashes -gt 0) { exit 1 } else { exit 0 }
