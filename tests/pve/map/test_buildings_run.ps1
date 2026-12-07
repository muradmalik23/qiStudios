param([switch]$Full)
Set-Location C:\Users\Murad\Documents\Projects\qiStudios
New-Item -ItemType Directory -Force build/logs/map | Out-Null
$godot = ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$a = @("--headless","--audio-driver","Dummy","--path",".","-s","res://tests/pve/map/test_buildings.gd")
if ($Full) { $a += @("--","--full") }
& $godot @a 2>&1 | Tee-Object -FilePath build/logs/map/test_buildings.log | Out-Null
$code = $LASTEXITCODE
Get-Content build/logs/map/test_buildings.log | Select-String -Pattern "FAIL|ERROR|SCRIPT|INFO|RESULT|at:" | Select-Object -First 120 | ForEach-Object { $_.Line }
"exit=$code"
