# Characters integration: parse-check a script. Usage: -File check.ps1 <res-or-path> [more...]
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Paths)
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..\..")).Path
Set-Location $root
$godot = Join-Path $root ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$bad = 0
foreach ($p in $Paths) {
    $out = & $godot --headless --audio-driver Dummy --path . --check-only -s $p 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0 -or $out -match "SCRIPT ERROR|Parse Error|ERROR:") { Write-Output "CHECK FAIL: $p"; Write-Output $out; $bad++ } else { Write-Output "CHECK OK: $p" }
}
exit $bad
