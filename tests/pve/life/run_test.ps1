param([string]$Test = "res://tests/pve/life/test_life_mount.gd", [string]$Log = "build/logs/life/test_life_mount.log", [int]$TimeoutSec = 400)
Set-Location (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)))
New-Item -ItemType Directory -Force build/logs/life | Out-Null
$exe = ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$p = Start-Process -FilePath $exe -ArgumentList @("--headless","--audio-driver","Dummy","--path",".","-s",$Test) -RedirectStandardOutput $Log -RedirectStandardError "$Log.err" -PassThru -NoNewWindow
$null = $p.Handle
if (-not $p.WaitForExit($TimeoutSec * 1000)) { $p.Kill(); "TIMEOUT" | Add-Content $Log }
"EXIT=$($p.ExitCode)" | Add-Content $Log
Get-Content $Log | Select-String -Pattern 'PASS|FAIL|INFO|RESULT|EXIT|TIMEOUT|LIFE_MOUNTED'
"--- errors ---"
Get-Content $Log, "$Log.err" | Select-String -Pattern 'ERROR|SCRIPT ERROR|Parse Error' | Select-Object -First 25
