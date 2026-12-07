param([string[]]$Scripts)
$godot = Join-Path $PSScriptRoot "..\..\..\.tools\godot\Godot_v4.6.3-stable_win64_console.exe"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..\..")
$fail = 0
$Scripts = @($Scripts | ForEach-Object { $_ -split "," } | Where-Object { $_ })
foreach ($s in $Scripts) {
  $out = & $godot --headless --audio-driver Dummy --path $root --check-only -s $s 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0 -or $out -match "SCRIPT ERROR|Parse Error") { Write-Output "PARSE FAIL $s"; Write-Output $out; $fail = 1 } else { Write-Output "PARSE OK $s" }
}
exit $fail
