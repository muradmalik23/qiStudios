$ErrorActionPreference = "Continue"
Set-Location (Join-Path $PSScriptRoot "..\..\..")
$godot = ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
New-Item -ItemType Directory -Force -Path build\logs\net | Out-Null
foreach ($s in @("res://autoload/Net.gd", "res://gameplay/mounts/net_mount.gd")) {
	$name = ($s -split "/")[-1]
	& $godot --headless --audio-driver Dummy --path . --check-only -s $s *> "build\logs\net\check_$name.log"
	Write-Output "CHECK $s exit=$LASTEXITCODE"
	Get-Content "build\logs\net\check_$name.log" | Select-String -Pattern "error|warning" -CaseSensitive:$false
}
