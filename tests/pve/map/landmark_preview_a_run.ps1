param([string]$Only = "bell", [string]$Extra = "", [string]$Log = "preview")
# landmarks-a preview capture runner: holds .tools\capture.lock while rendering.
$ErrorActionPreference = "Continue"
Set-Location (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSCommandPath))))
$lock = ".tools\capture.lock"
while ($true) {
	try { New-Item -ItemType File -Path $lock -ErrorAction Stop | Out-Null; break } catch { Start-Sleep -Seconds 30 }
}
try {
	New-Item -ItemType Directory -Force build/logs/map | Out-Null
	$args2 = @("--audio-driver", "Dummy", "--path", ".", "--resolution", "1600x900", "-s", "res://tests/pve/map/landmark_preview_a.gd", "--", "only=$Only")
	if ($Extra -ne "") { $args2 += $Extra.Split(" ") }
	& .tools\godot\Godot_v4.6.3-stable_win64_console.exe @args2 *> "build/logs/map/landmarks_a_$Log.log"
	Get-Content "build/logs/map/landmarks_a_$Log.log" | Select-String 'PASS|FAIL|INFO|SHOT|RESULT|SCRIPT ERROR|SHADER ERROR|error\(|at: res' | Where-Object { $_.Line -notmatch 'AudioSynth' } | Select-Object -First 60
} finally {
	Remove-Item $lock -ErrorAction SilentlyContinue
}
