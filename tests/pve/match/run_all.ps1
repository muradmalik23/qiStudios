param([string]$Only = "", [int]$TimeoutSec = 900)
# Runs every Match test sequentially (each with a hard timeout); prints per-test exit code + summary line.
$root = "C:\Users\Murad\Documents\Projects\qiStudios"
$tests = @("test_route","test_sectors","test_objectives","test_wave_director","test_wave_raid","test_economy","test_economy_sim","test_escort","test_boss","test_boss_prewarm","test_extraction","test_markers","test_announcer","test_full_match","test_wipe","test_net_snapshot")
if ($Only -ne "") { $tests = $Only.Split(",") }
$godot = "$root\.tools\godot\Godot_v4.6.3-stable_win64_console.exe"
New-Item -ItemType Directory -Force -Path "$root\build\logs\match" | Out-Null
$fails = @()
foreach ($t in $tests) {
  $stamp = Get-Date -Format HHmmss
  $log = "$root\build\logs\match\all_${t}_$stamp.log"
  $err = "$root\build\logs\match\all_${t}_$stamp.err.log"
  $p = Start-Process -FilePath $godot -ArgumentList @("--headless","--audio-driver","Dummy","--path","`"$root`"","-s","res://tests/pve/match/$t.gd") -RedirectStandardOutput $log -RedirectStandardError $err -NoNewWindow -PassThru
  $null = $p.Handle  # cache handle so ExitCode is available after exit
  if (-not $p.WaitForExit($TimeoutSec * 1000)) { try { $p.Kill() } catch {} ; $code = "TIMEOUT" } else { $code = $p.ExitCode }
  $summary = (Select-String -Path $log,$err -Pattern 'passed|ALL PASS|RESULT' -ErrorAction SilentlyContinue | Select-Object -Last 1).Line
  $errs = (Select-String -Path $log,$err -Pattern 'SCRIPT ERROR|Parse Error' -ErrorAction SilentlyContinue | Where-Object { $_.Line -match 'match|Match' } | Select-Object -First 3 | ForEach-Object { $_.Line }) -join " || "
  $fl = (Select-String -Path $log -Pattern '^\s*FAIL' -ErrorAction SilentlyContinue | Select-Object -First 5 | ForEach-Object { $_.Line }) -join " || "
  Write-Output "[$t] exit=$code :: $summary"
  if ($fl) { Write-Output "   FAILS: $fl" }
  if ($errs) { Write-Output "   SCRIPT ERRORS: $errs" }
  if ("$code" -ne "0") { $fails += $t }
}
Write-Output "FAILED TESTS: $($fails -join ',')"
