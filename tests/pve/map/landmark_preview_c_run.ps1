param([string]$Which = "ross", [string]$Tag = "", [string]$Views = "")
$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..\..")).Path
Set-Location $Repo
$Godot = ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$Lock = ".tools\capture.lock"
New-Item -ItemType Directory -Force build\logs\map | Out-Null
if ($Tag -eq "") { $Tag = $Which }
$have = $false
for ($i = 0; $i -lt 60 -and -not $have; $i++) {
    try { New-Item -ItemType File -Path $Lock -ErrorAction Stop | Out-Null; Set-Content $Lock "landmarks-c preview $Tag pid=$PID"; $have = $true }
    catch { Write-Host "lock held, waiting 30s"; Start-Sleep 30 }
}
if (-not $have) { Write-Host "no lock"; exit 2 }
try {
    $log = "build\logs\map\preview_c_$Tag.log"
    $a = @("--path", $Repo, "--audio-driver", "Dummy", "--rendering-driver", "vulkan", "--resolution", "1600x900", "--windowed", "-s", "res://tests/pve/map/landmark_preview_c.gd", "--", "--which=$Which", "--tag=$Tag")
    if ($Views -ne "") { $a += "--views=$Views" }
    $p = Start-Process -FilePath $Godot -ArgumentList $a -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    $null = $p.Handle
    if (-not $p.WaitForExit(15 * 60 * 1000)) { $p.Kill(); Write-Host "TIMEOUT" }
    Get-Content $log | Select-String "preview_c|SCRIPT ERROR|ERROR|shader|Shader" | Select-Object -First 40 | ForEach-Object { $_.Line }
    Get-Content "$log.err" | Select-String "RossAde|Mackey|Walc|landmark|preview_c|shader" | Select-Object -First 40 | ForEach-Object { "[err] " + $_.Line }
} finally { Remove-Item $Lock -Force -ErrorAction SilentlyContinue }
