param([string]$Test)
# Runs one Match test headless, logs to build/logs/match/<test>.log, prints key lines + real exit code.
$root = "C:\Users\Murad\Documents\Projects\qiStudios"
$godot = "$root\.tools\godot\Godot_v4.6.3-stable_win64_console.exe"
New-Item -ItemType Directory -Force -Path "$root\build\logs\match" | Out-Null
$log = "$root\build\logs\match\$Test.log"
cmd /c "`"$godot`" --headless --audio-driver Dummy --path `"$root`" -s res://tests/pve/match/$Test.gd > `"$log`" 2>&1"
$code = $LASTEXITCODE
Select-String -Path $log -Pattern 'FAIL|SCRIPT ERROR|Parse Error|ERROR:|PASS:|===|  info|checks passed' | ForEach-Object { $_.Line }
Write-Output "EXIT CODE: $code"
