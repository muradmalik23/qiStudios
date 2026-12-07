## Capture a screenshot of an enemy/boss under .tools\capture.lock (Vulkan, windowed).
## Usage: powershell -File tests/pve/enemies/capture.ps1 -Type scooter [-Extra "dist=6,yaw_deg=60,phase=2"] [-Out build/screens/enemies/x.png]
## -Extra accepts either an array ("a=1","b=2") or ONE comma/space-joined string ("a=1,b=2") - powershell -File passes arrays as one string.
param(
  [Parameter(Mandatory = $true)][string]$Type,
  [string[]]$Extra = @(),
  [string]$Out = ""
)
$ErrorActionPreference = "Continue"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..\..")
Set-Location $root
$lock = Join-Path $root ".tools\capture.lock"
$godot = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
New-Item -ItemType Directory -Force -Path (Join-Path $root "build\logs\enemies") | Out-Null
$got = $false
for ($i = 0; $i -lt 60 -and -not $got; $i++) {
  try { New-Item -ItemType File -Path $lock -ErrorAction Stop | Out-Null; $got = $true }
  catch { Start-Sleep -Seconds 30 }
}
if (-not $got) { Write-Output "CAPTURE FAIL: capture.lock busy for 30 min"; exit 2 }
try {
  $flat = @()
  foreach ($e in $Extra) { $flat += ($e -split '[,\s]+' | Where-Object { $_ -ne "" }) }
  $userArgs = @("type=$Type") + $flat
  if ($Out -ne "") { $userArgs += "out=$Out" }
  $tag = if ($Out -ne "") { [IO.Path]::GetFileNameWithoutExtension($Out) } else { $Type }
  $log = Join-Path $root "build\logs\enemies\capture_$tag.log"
  Write-Output ("args: " + ($userArgs -join " "))
  $p = Start-Process -FilePath $godot -ArgumentList (@("--audio-driver", "Dummy", "--path", ".", "--resolution", "1280x720", "-s", "res://tests/pve/enemies/capture_enemy.gd", "--") + $userArgs) -NoNewWindow -Wait -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
  $code = $p.ExitCode
  Select-String -Path $log, "$log.err" -Pattern "CAPTURE|SCRIPT ERROR|Parse Error" | ForEach-Object { $_.Line }
  exit $code
}
finally {
  Remove-Item -Force $lock -ErrorAction SilentlyContinue
}
