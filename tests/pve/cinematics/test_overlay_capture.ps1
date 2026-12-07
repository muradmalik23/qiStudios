param([string]$Resolution = '1920x1080', [int]$TimeoutSec = 120)
# Overlay title-card capture under .tools\capture.lock (Vulkan, Dummy audio).
# Usage: powershell -NoProfile -File tests/pve/cinematics/test_overlay_capture.ps1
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
  $log = 'build/logs/cinematics/test_overlay_capture.log'
  $out = ($outDir -replace '\\', '/')
  $argList = @('--audio-driver', 'Dummy', '--path', '.', '--resolution', $Resolution, '--position', '0,0',
    '-s', 'res://tests/pve/cinematics/test_overlay_capture.gd', '--', "--out=$out")
  $p = Start-Process -FilePath $godot -ArgumentList $argList -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
  if (-not $p.WaitForExit($TimeoutSec * 1000)) { $p.Kill(); Write-Host 'CAPTURE: timeout' }
  Get-Content $log | Where-Object { $_ -match '^CAPTURE|^INFO' } | ForEach-Object { Write-Host $_ }
  Select-String -Path $log, "$log.err" -Pattern 'CutsceneOverlay|test_overlay_capture' | Select-Object -First 10 | ForEach-Object { Write-Host "  OURS: $($_.Line)" }
} finally {
  Remove-Item -Force $lock -ErrorAction SilentlyContinue
}
