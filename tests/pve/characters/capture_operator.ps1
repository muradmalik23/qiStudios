# Vulkan capture of OperatorCharacter sheets under .tools\capture.lock.
# Usage: powershell -ExecutionPolicy Bypass -File tests/pve/characters/capture_operator.ps1 [-Sheet locomotion]
param([string]$Sheet = "")
$ErrorActionPreference = "Continue"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..\..")
Set-Location $root
$lock = Join-Path $root ".tools\capture.lock"
$godot = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
New-Item -ItemType Directory -Force -Path (Join-Path $root "build\logs\characters") | Out-Null
$got = $false
for ($i = 0; $i -lt 45 -and -not $got; $i++) {
  try { New-Item -ItemType File -Path $lock -ErrorAction Stop | Out-Null; $got = $true }
  catch { Start-Sleep -Seconds 20 }
}
if (-not $got) { Write-Output "CAPTURE FAIL: capture.lock busy"; exit 2 }
try {
  $log = Join-Path $root "build\logs\characters\capture_operator.log"
  $a = @("--audio-driver", "Dummy", "--path", ".", "--resolution", "1600x900", "-s", "res://tests/pve/characters/capture_operator.gd")
  if ($Sheet -ne "") { $a += @("--", "sheet=$Sheet") }
  $p = Start-Process -FilePath $godot -ArgumentList $a -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
  $null = $p.Handle
  if (-not $p.WaitForExit(120000)) { try { $p.Kill() } catch {}; Write-Output "CAPTURE FAIL: timeout" }
  Select-String -Path $log, "$log.err" -Pattern "CAPTURE|SCRIPT ERROR|Parse Error|^ERROR" | Select-Object -First 30 | ForEach-Object { $_.Line }
  exit $p.ExitCode
}
finally {
  Remove-Item -Force $lock -ErrorAction SilentlyContinue
}
