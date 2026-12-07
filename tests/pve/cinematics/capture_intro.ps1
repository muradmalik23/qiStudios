param(
  [int]$Pc = 4,
  [switch]$Standalone,
  [string]$Shots = '',
  [string]$Tag = '',
  [string]$Resolution = '1920x1080',
  [int]$TimeoutSec = 420
)
# Intro capture under .tools\capture.lock (atomic create, 30 s retry, deleted in finally). Vulkan, Dummy audio.
# Example: powershell -NoProfile -File tests/pve/cinematics/capture_intro.ps1 -Pc 4
$ErrorActionPreference = 'Stop'
$repo = Resolve-Path (Join-Path $PSScriptRoot '..\..\..')
Set-Location $repo
$godot = Join-Path $repo '.tools\godot\Godot_v4.6.3-stable_win64_console.exe'
$lock = Join-Path $repo '.tools\capture.lock'
$outDir = Join-Path $repo 'build\captures\cinematics'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
New-Item -ItemType Directory -Force -Path 'build\logs\cinematics' | Out-Null
$deadline = (Get-Date).AddSeconds(1800)
while ($true) {
  try { New-Item -ItemType File -Path $lock -ErrorAction Stop | Out-Null; break }
  catch {
    if ((Get-Date) -gt $deadline) { Write-Host 'CAPTURE: lock wait timeout'; exit 2 }
    Write-Host 'CAPTURE: lock held, retrying in 30 s'
    Start-Sleep -Seconds 30
  }
}
try {
  $mode = if ($Standalone) { 'standalone' } else { 'world' }
  $log = "build/logs/cinematics/capture_intro_${mode}$Tag.log"
  $out = ($outDir -replace '\\', '/')
  $argList = @('--audio-driver', 'Dummy', '--path', '.', '--resolution', $Resolution, '--position', '0,0',
    '-s', 'res://tests/pve/cinematics/capture_intro.gd', '--', "--out=$out", "--pc=$Pc")
  if ($Standalone) { $argList += '--standalone' }
  if ($Shots -ne '') { $argList += "--shots=$Shots" }
  if ($Tag -ne '') { $argList += "--tag=$Tag" }
  $env:CINE_PROBE_LOG = "1"
  $p = Start-Process -FilePath $godot -ArgumentList $argList -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
  if (-not $p.WaitForExit($TimeoutSec * 1000)) { $p.Kill(); Write-Host 'CAPTURE: timeout' }
  Get-Content $log | Where-Object { $_ -match '^CAPTURE' } | ForEach-Object { Write-Host $_ }
  $errs = @(Select-String -Path $log, "$log.err" -Pattern 'SCRIPT ERROR|ERROR:' | Select-Object -First 12)
  Write-Host "CAPTURE: $(@(Select-String -Path $log, "$log.err" -Pattern 'SCRIPT ERROR|ERROR:').Count) error lines (first 12):"
  foreach ($e in $errs) { Write-Host "  $($e.Line)" }
  $mine = @(Select-String -Path $log, "$log.err" -Pattern 'CutsceneDirector|capture_intro' | Select-Object -First 12)
  foreach ($e in $mine) { Write-Host "  OURS: $($e.Line)" }
} finally {
  Remove-Item -Force $lock -ErrorAction SilentlyContinue
}
