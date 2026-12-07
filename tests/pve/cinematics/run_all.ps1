# Cinematics test runner: parse checks + every tests/pve/cinematics/test_*.gd (headless, Dummy audio)
# + 2-process 127.0.0.1 runs of test_intro_lan.gd (host + client): $LanRuns x vote, 1 x pending_skip, 1 x natural_end.
# Usage: powershell -NoProfile -File tests/pve/cinematics/run_all.ps1 [-SkipLan] [-LanOnly]
param([switch]$SkipLan, [switch]$LanOnly, [int]$LanPort = 24577, [int]$LanRuns = 3)
$ErrorActionPreference = "Continue"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..\..")
Set-Location $root
$godot = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$logDir = Join-Path $root "build\logs\cinematics"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$fail = 0

function Show-Errors([string]$log) {
    # Error lines that mention Cinematics Worker C files (other teams' errors are reported as a count only).
    $mine = Select-String -Path $log -Pattern "IntroSync|CutsceneOverlay|cinematic_mount|tests/pve/cinematics" | Where-Object { $_.Line -match "ERROR|error" }
    $mine | ForEach-Object { Write-Output ("    ERR(ours): " + $_.Line.Trim()) }
    return @($mine).Count
}

if (-not $LanOnly) {
  $scripts = @("res://ui/CutsceneOverlay.gd", "res://gameplay/cinematics/IntroSync.gd", "res://gameplay/mounts/cinematic_mount.gd")
  foreach ($s in $scripts) {
      $out = & $godot --headless --audio-driver Dummy --path . --check-only -s $s 2>&1 | Out-String
      if ($LASTEXITCODE -ne 0 -or ($out -match "SCRIPT ERROR|Parse Error")) { Write-Output "FAIL: parse $s"; Write-Output $out; $fail++ } else { Write-Output "PASS: parse $s" }
  }

  $tests = Get-ChildItem -Path (Join-Path $root "tests\pve\cinematics") -Filter "test_*.gd" | Where-Object { $_.Name -ne "test_intro_lan.gd" -and $_.Name -ne "test_overlay_capture.gd" } | Sort-Object Name
  foreach ($t in $tests) {
      $res = "res://tests/pve/cinematics/" + $t.Name
      $log = Join-Path $logDir ($t.BaseName + ".log")
      & $godot --headless --audio-driver Dummy --path . -s $res *> $log
      $code = $LASTEXITCODE
      Get-Content $log | Where-Object { $_ -match "^(PASS|FAIL|RESULT|INFO):" } | ForEach-Object { Write-Output ("  [" + $t.BaseName + "] " + $_) }
      $errs = (Select-String -Path $log -Pattern "SCRIPT ERROR|ERROR:" | Measure-Object).Count
      $ours = Show-Errors $log
      if ($code -ne 0) { Write-Output ("FAIL: " + $t.Name + " exit " + $code + " (" + $errs + " error lines total, " + $ours + " ours; log " + $log + ")"); $fail++ }
      else { Write-Output ("PASS: " + $t.Name + " (" + $errs + " error lines total, " + $ours + " ours)") }
  }
}

if (-not $SkipLan) {
  $runs = @()
  for ($r = 1; $r -le $LanRuns; $r++) { $runs += ,@("vote", $r) }
  $runs += ,@("pending_skip", 1)
  $runs += ,@("natural_end", 1)
  $idx = 0
  foreach ($run in $runs) {
    $scen = $run[0]; $n = $run[1]
    $tag = "lan_" + $scen + "_run" + $n
    $hostLog = Join-Path $logDir ("lan_host_" + $scen + "_run$n.log"); $hostErr = Join-Path $logDir ("lan_host_" + $scen + "_run$n.err.log")
    $cliLog = Join-Path $logDir ("lan_client_" + $scen + "_run$n.log"); $cliErr = Join-Path $logDir ("lan_client_" + $scen + "_run$n.err.log")
    $port = $LanPort + $idx; $idx++
    $base = "--headless --audio-driver Dummy --path `"$root`" -s res://tests/pve/cinematics/test_intro_lan.gd -- --scenario=$scen"
    $h = Start-Process -FilePath $godot -ArgumentList "$base --role=host --port=$port" -RedirectStandardOutput $hostLog -RedirectStandardError $hostErr -PassThru -NoNewWindow
    $null = $h.Handle
    Start-Sleep -Milliseconds 1500
    $c = Start-Process -FilePath $godot -ArgumentList "$base --role=client --port=$port" -RedirectStandardOutput $cliLog -RedirectStandardError $cliErr -PassThru -NoNewWindow
    $null = $c.Handle
    foreach ($p in @($h, $c)) { if (-not $p.WaitForExit(90000)) { try { $p.Kill() } catch {} } }
    $h.WaitForExit(); $c.WaitForExit()
    foreach ($pair in @(@("host", $hostLog, $h), @("client", $cliLog, $c))) {
        Get-Content $pair[1] | Where-Object { $_ -match "^(PASS|FAIL|RESULT|INFO|LAN_)" -or $_ -match "IntroSync .*(start received|playback began|prepare)" } | ForEach-Object { Write-Output ("  [" + $tag + "_" + $pair[0] + "] " + $_) }
        if ($pair[2].ExitCode -ne 0) { Write-Output ("FAIL: test_intro_lan " + $scen + " run $n " + $pair[0] + " exit " + $pair[2].ExitCode); $fail++ } else { Write-Output ("PASS: test_intro_lan " + $scen + " run $n " + $pair[0]) }
    }
    if ($scen -eq "vote") {
      # Cross-check from the logs (the host also asserts this in GDScript via the LanProbe RPC).
      $ht = Select-String -Path $hostLog -Pattern "LAN_START .* t=([0-9.]+)" | Select-Object -First 1
      $ct = Select-String -Path $cliLog -Pattern "LAN_START .* t=([0-9.]+)" | Select-Object -First 1
      if ($ht -and $ct) {
          $dt = [math]::Abs([double]$ht.Matches[0].Groups[1].Value - [double]$ct.Matches[0].Groups[1].Value)
          $ms = [int]($dt * 1000)
          if ($dt -lt 0.25) { Write-Output ("PASS: LAN vote run $n start sync host/client delta " + $ms + " ms") } else { Write-Output ("FAIL: LAN vote run $n start sync host/client delta " + $ms + " ms"); $fail++ }
      } else { Write-Output "FAIL: LAN vote run $n start sync (missing LAN_START line)"; $fail++ }
    }
  }
}

Write-Output ("TOTAL FAILURES: " + $fail)
exit $fail
