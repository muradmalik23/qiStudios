param([string]$Mode = "on", [int]$Dur = 75, [string]$Tag = "before", [string]$Res = "1920x1080", [switch]$Spin, [switch]$Bisect, [switch]$Fullscreen)
# HUD perf probe in a real solo match. Mode: on | hidden | off (off = HUD fully disabled, the A/B baseline)
#   | ab (in-run A/B: phases on/off every 6 s; -Bisect adds one "-<widget>" phase per widget). Prints HUD_PERF / HUD_AB.
Set-Location "C:\Users\Murad\Documents\Projects\qiStudios"
$lock = ".tools\capture.lock"
$t0 = Get-Date
while ($true) {
	try { New-Item -ItemType File -Path $lock -ErrorAction Stop | Out-Null; Set-Content $lock "perf_probe.ps1 tag=$Tag pid=$PID $(Get-Date -Format o)"; break } catch { if (((Get-Date) - $t0).TotalSeconds -gt 1800) { Write-Host "lock timeout"; exit 1 }; Start-Sleep 3 }
}
try {
	$exe = ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
	$port = 30000 + 2 * (Get-Random -Maximum 15000)
	$log = "build\logs\hud\perf_${Tag}_${Mode}.log"
	$a = "--audio-driver Dummy --path . --resolution $Res"
	if ($Fullscreen) { $a += " --fullscreen" }
	$a += " -- --host --name=Murad --autostart --expect=1 --skip_intro --port=$port --quit_after=$Dur --hud_perf_mode=$Mode"
	if ($Mode -eq "on") { $a = $a -replace '--hud_perf_mode=on', '--hud_perf' }
	if ($Spin) { $a += " --hud_perf_spin"; $log = $log -replace '\.log$', '_spin.log' }
	if ($Bisect) { $a += " --hud_perf_bisect"; $log = $log -replace '\.log$', '_bisect.log' }
	$p = Start-Process -FilePath $exe -ArgumentList $a -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -NoNewWindow
	$null = $p.WaitForExit(($Dur + 90) * 1000)
	if (-not $p.HasExited) { $p.Kill() }
	Select-String -Path $log -Pattern "HUD_PERF|HUD_AB" | % Line
	Select-String -Path "$log.err" -Pattern "hud/" | Select -First 10 | % Line
} finally { Remove-Item $lock -ErrorAction SilentlyContinue }
