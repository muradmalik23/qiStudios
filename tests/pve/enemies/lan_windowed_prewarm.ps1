param([int]$Runs = 3, [string]$Extra = "--enemy_smoke=10", [string]$Tag = "lan_windowed")
# Windowed (Vulkan) LAN loads to check client stability with EnemyPrewarm. Holds .tools\capture.lock.
# Control (prewarm off): -Extra "--enemy_smoke=10 --no_enemy_prewarm" -Tag lan_windowed_ctl
$Repo = "C:\Users\Murad\Documents\Projects\qiStudios"
Set-Location $Repo
$Lock = Join-Path $Repo ".tools\capture.lock"
$deadline = (Get-Date).AddMinutes(40)
$have = $false
while (-not $have) {
    try { New-Item -ItemType File -Path $Lock -ErrorAction Stop | Out-Null; Set-Content -Path $Lock -Value "enemies $Tag pid=$PID $(Get-Date -Format o)"; $have = $true }
    catch { if ((Get-Date) -gt $deadline) { Write-Host "lock timeout"; exit 2 }; Start-Sleep -Seconds 15 }
}
try {
    for ($i = 1; $i -le $Runs; $i++) {
        $out = "build\logs\enemies\${Tag}_$i.txt"
        powershell -File tools\run_lan_test.ps1 -Windowed -Port 0 -Timeout 150 -ExtraArgs $Extra *> $out
        Write-Host "run $i exit=$LASTEXITCODE"
        Get-Content $out | Select-String "^(host|client1)\s|PASS: LAN|FAIL: LAN|logs=" | % { "   " + $_.Line }
    }
} finally { Remove-Item -Path $Lock -Force -ErrorAction SilentlyContinue }
