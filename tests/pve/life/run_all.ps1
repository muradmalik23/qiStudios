Set-Location (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)))
$tests = @("test_life_mount","test_npc_pathing","test_visual_students","test_traffic_roads","test_vehicle_enter_drive_exit","test_vehicle_scenes","test_traffic_world")
$summary = @()
foreach ($t in $tests) {
  $log = "build/logs/life/sweep_$t.log"
  $out = & powershell -NoProfile -File tests/pve/life/run_test.ps1 -Test "res://tests/pve/life/$t.gd" -Log $log -TimeoutSec 600
  $res = ($out | Select-String -Pattern 'RESULT' | Select-Object -Last 1)
  $exit = ($out | Select-String -Pattern '^EXIT=' | Select-Object -Last 1)
  $fails = ($out | Select-String -Pattern '^FAIL' | Measure-Object).Count
  $summary += "$t :: $res :: $exit :: FAIL lines=$fails"
}
foreach ($ps in @("test_vehicle_net_sync.ps1","test_vehicle_world_lan.ps1")) {
  $log = "build/logs/life/sweep_$ps.log"
  & powershell -NoProfile -File "tests/pve/life/$ps" *> $log
  $summary += "$ps :: exit=$LASTEXITCODE :: " + ((Get-Content $log | Select-String -Pattern 'TEST PASS|TEST FAIL' | Select-Object -Last 1))
}
$summary | Set-Content build/logs/life/sweep_summary.txt
$summary
