param([string]$Log = "build\logs\cinematics\import.log")
# Runs a Godot headless --import while holding .tools\import.lock (atomic create, retry every 30 s).
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot "..\..")
$lock = ".tools\import.lock"
$godot = ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
New-Item -ItemType Directory -Force (Split-Path $Log) | Out-Null
$got = $false
for ($i = 0; $i -lt 60; $i++) {
    try { New-Item -ItemType File -Path $lock -ErrorAction Stop | Out-Null; $got = $true; break }
    catch { Write-Output "import.lock busy, retry in 30 s"; Start-Sleep -Seconds 30 }
}
if (-not $got) { Write-Output "could not acquire import.lock"; exit 2 }
try {
    "worker-B cinematics import $(Get-Date -Format o)" | Set-Content $lock
    $ErrorActionPreference = 'Continue'
    cmd /c "`"$godot`" --headless --audio-driver Dummy --path . --import > `"$Log`" 2>&1"
    Write-Output "import exit=$LASTEXITCODE"
}
finally {
    Remove-Item -Force $lock -ErrorAction SilentlyContinue
}
