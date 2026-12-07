param([string]$Files = "procgen/HovdeHallBuilder.gd,procgen/PmuBuilder.gd", [string]$Which = "")
$ErrorActionPreference = "Continue"
$g = ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
New-Item -ItemType Directory -Force build/logs/map | Out-Null
foreach ($f in $Files.Split(",")) {
  if ($f -eq "") { continue }
  $log = "build/logs/map/check_" + [IO.Path]::GetFileNameWithoutExtension($f) + ".log"
  cmd /c "$g --headless --audio-driver Dummy --path . --check-only -s res://$f > $log 2>&1"
  Write-Output "=== $f"
  Get-Content $log | Select-String -Pattern "$([IO.Path]::GetFileName($f))|Parse Error|SCRIPT ERROR" | Select-Object -First 15 | ForEach-Object { $_.Line }
}
if ($Which -ne "") {
  foreach ($w in $Which.Split(",")) {
    $log = "build/logs/map/headless_b_$w.log"
    cmd /c "$g --headless --audio-driver Dummy --path . -s res://tests/pve/map/landmark_preview_b.gd -- --which=$w --nocapture > $log 2>&1"
    Write-Output "=== run $w"
    Get-Content $log | Select-String -Pattern "PASS|FAIL|tris|landmark|Builder|ERROR|osm|entrance|omni" | Select-Object -First 40 | ForEach-Object { $_.Line }
  }
}
