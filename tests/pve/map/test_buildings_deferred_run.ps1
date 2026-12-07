Set-Location C:\Users\Murad\Documents\Projects\qiStudios
New-Item -ItemType Directory -Force build/logs/map | Out-Null
$godot = ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$a = @("--headless","--audio-driver","Dummy","--path",".","-s","res://tests/pve/map/test_buildings_deferred.gd")
& $godot @a 2>&1 | Tee-Object -FilePath build/logs/map/test_buildings_deferred.log | Out-Null
$code = $LASTEXITCODE
Get-Content build/logs/map/test_buildings_deferred.log | Select-String -Pattern "FAIL|ERROR|SCRIPT|INFO|RESULT|at:" | Select-Object -First 150 | ForEach-Object { $_.Line }
"exit=$code"
