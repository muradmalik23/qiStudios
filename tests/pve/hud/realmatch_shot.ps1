param([int]$ShotAt = 25, [string]$Out = "build/captures/hud/hud_realmatch_solo.png", [string]$Res = "1920x1080")
Set-Location "C:\Users\Murad\Documents\Projects\qiStudios"
$lock = ".tools\capture.lock"
$t0 = Get-Date
while ($true) {
	try { New-Item -ItemType File -Path $lock -ErrorAction Stop | Out-Null; break } catch { if (((Get-Date) - $t0).TotalSeconds -gt 600) { Write-Host "lock timeout"; exit 1 }; Start-Sleep 3 }
}
try {
	$exe = ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
	$abs = (Join-Path (Get-Location) $Out) -replace '\\','/'
	$port = 30000 + 2 * (Get-Random -Maximum 15000)
	$args = "--audio-driver Dummy --path . --resolution $Res -- --host --name=Murad --autostart --expect=1 --skip_intro --port=$port --quit_after=$($ShotAt+90) --hud_probe --hud_shot=$abs --hud_shot_at=$ShotAt"
	$p = Start-Process -FilePath $exe -ArgumentList $args -RedirectStandardOutput build\logs\hud\realmatch.log -RedirectStandardError build\logs\hud\realmatch.err.log -PassThru -NoNewWindow
	$null = $p.WaitForExit(($ShotAt + 150) * 1000)
	if (-not $p.HasExited) { $p.Kill() }
	Select-String -Path build\logs\hud\realmatch.log -Pattern "HUD_" | Select -Last 4 | % Line
	Select-String -Path build\logs\hud\realmatch.err.log -Pattern "hud/" | Select -First 10 | % Line
} finally { Remove-Item $lock -ErrorAction SilentlyContinue }
