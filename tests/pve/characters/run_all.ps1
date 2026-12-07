# Runs every tests/pve/characters/test_operator_*.gd headless. Logs -> build/logs/characters/<name>.log
# Usage: powershell -ExecutionPolicy Bypass -File tests/pve/characters/run_all.ps1 [-Filter test_operator_ik] [-TimeoutSec 45]
param(
    [string]$Filter = "",
    [int]$TimeoutSec = 90
)
$ErrorActionPreference = "Stop"
$repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..\..")).Path
$godot = Join-Path $repo ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$logDir = Join-Path $repo "build\logs\characters"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null

$tests = Get-ChildItem -Path $PSScriptRoot -Filter "test_operator_*.gd" | Sort-Object Name
if ($Filter -ne "") { $tests = $tests | Where-Object { $_.BaseName -like "*$Filter*" } }

$results = @()
$anyFail = $false
foreach ($t in $tests) {
    $name = $t.BaseName
    $log = Join-Path $logDir "$name.log"
    $errLog = Join-Path $logDir "$name.stderr.log"
    $res = "res://tests/pve/characters/$($t.Name)"
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process -FilePath $godot -ArgumentList @("--headless", "--audio-driver", "Dummy", "--path", "`"$repo`"", "-s", $res) `
        -RedirectStandardOutput $log -RedirectStandardError $errLog -PassThru -NoNewWindow
    $null = $p.Handle  # cache handle so ExitCode is available after exit
    $timedOut = $false
    if (-not $p.WaitForExit($TimeoutSec * 1000)) {
        $timedOut = $true
        try { $p.Kill() } catch {}
        $p.WaitForExit()
    }
    $sw.Stop()
    $code = if ($timedOut) { -1 } else { $p.ExitCode }
    $text = ""
    if (Test-Path $log) { $text += (Get-Content $log -Raw) }
    if (Test-Path $errLog) {
        $e = Get-Content $errLog -Raw
        if ($e) { $text += "`n" + $e; Add-Content -Path $log -Value "`n----- stderr -----`n$e" }
        Remove-Item $errLog -ErrorAction SilentlyContinue
    }
    $lines = $text -split "`r?`n"
    $pass = ($lines | Where-Object { $_ -match '^PASS: ' }).Count
    $fail = ($lines | Where-Object { $_ -match '^FAIL: ' }).Count
    $infoN = ($lines | Where-Object { $_ -match '^INFO: ' }).Count
    $errs = @($lines | Where-Object { $_ -match 'SCRIPT ERROR|^ERROR:|Parse Error' })
    $status = "PASS"
    if ($timedOut) { $status = "TIMEOUT" }
    elseif ($code -ne 0 -or $fail -gt 0) { $status = "FAIL" }
    elseif ($pass -eq 0) { $status = "NO-CHECKS" }
    if ($status -ne "PASS") { $anyFail = $true }
    $results += [pscustomobject]@{
        Test = $name; Status = $status; Exit = $code; Pass = $pass; Fail = $fail; Info = $infoN
        Errors = $errs.Count; Sec = [math]::Round($sw.Elapsed.TotalSeconds, 1)
    }
    if ($fail -gt 0) {
        Write-Host "--- $name failures:" -ForegroundColor Red
        $lines | Where-Object { $_ -match '^FAIL: ' } | ForEach-Object { Write-Host "  $_" }
    }
    if ($errs.Count -gt 0) {
        Write-Host "--- $name engine/script errors (first 10):" -ForegroundColor Yellow
        $errs | Select-Object -First 10 | ForEach-Object { Write-Host "  $_" }
    }
}

$results | Format-Table -AutoSize | Out-String | Write-Host
Write-Host "Logs: $logDir"
if ($anyFail) { Write-Host "CHARACTER TESTS: FAILURES" -ForegroundColor Red; exit 1 }
Write-Host "CHARACTER TESTS: ALL PASS" -ForegroundColor Green
exit 0
