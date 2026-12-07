param(
  [string[]]$Scenarios = @('combat'),
  [string[]]$Resolutions = @('1920x1080','2560x1440'),
  [string]$OutDir = 'build/captures/hud',
  [string]$Tag = '',
  [string]$Extra = '',
  [int]$LockWaitSec = 600
)
# HUD screenshot capture under .tools\capture.lock (ARCHITECTURE §0.3).
# Example: powershell -File tests/pve/hud/capture.ps1 -Scenarios combat,downed -Resolutions 1920x1080
$ErrorActionPreference = 'Stop'
$Scenarios = @($Scenarios | ForEach-Object { $_ -split ',' } | Where-Object { $_ -ne '' })
$Resolutions = @($Resolutions | ForEach-Object { $_ -split ',' } | Where-Object { $_ -ne '' })
$repo = 'C:\Users\Murad\Documents\Projects\qiStudios'
Set-Location $repo
$godot = Join-Path $repo '.tools\godot\Godot_v4.6.3-stable_win64_console.exe'
$lock = Join-Path $repo '.tools\capture.lock'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
New-Item -ItemType Directory -Force -Path 'build/logs/hud' | Out-Null
$deadline = (Get-Date).AddSeconds($LockWaitSec)
while ($true) {
  try { New-Item -ItemType File -Path $lock -ErrorAction Stop | Out-Null; break }
  catch {
    if ((Get-Date) -gt $deadline) { Write-Host "CAPTURE: lock wait timeout"; exit 2 }
    Start-Sleep -Seconds 5
  }
}
try {
  foreach ($sc in $Scenarios) {
    foreach ($res in $Resolutions) {
      $name = "hud_${sc}_${res}$Tag.png"
      $out = (Join-Path (Resolve-Path $OutDir) $name) -replace '\\','/'
      $log = "build/logs/hud/capture_${sc}_${res}$Tag.log"
      $argList = @('--audio-driver','Dummy','--path','.','--resolution',$res,'--position','0,0','res://tests/pve/hud/HudPreview.tscn','--',"--scenario=$sc","--shot=$out","--size=$res")
      if ($Extra -ne '') { $argList += $Extra.Split(' ') }
      $p = Start-Process -FilePath $godot -ArgumentList $argList -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
      if (-not $p.WaitForExit(60000)) { $p.Kill(); Write-Host "CAPTURE: timeout $name" }
      $shot = Select-String -Path $log -Pattern 'HUDPREVIEW_SHOT' | Select-Object -Last 1
      $errs = @(Select-String -Path $log,"$log.err" -Pattern 'SCRIPT ERROR|ERROR:' | Select-Object -First 8)
      Write-Host "CAPTURE: $name -> $($shot.Line)"
      foreach ($e in $errs) { Write-Host "  $($e.Line)" }
    }
  }
} finally {
  Remove-Item -Force $lock -ErrorAction SilentlyContinue
}
