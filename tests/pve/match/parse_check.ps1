param([string[]]$Files)
$godot = "C:\Users\Murad\Documents\Projects\qiStudios\.tools\godot\Godot_v4.6.3-stable_win64_console.exe"
New-Item -ItemType Directory -Force -Path "C:\Users\Murad\Documents\Projects\qiStudios\build\logs\match" | Out-Null
$fail = 0
$all = @(); foreach ($x in $Files) { $all += ($x -split ',') | Where-Object { $_ -ne '' } }
foreach ($f in $all) {
  $out = & $godot --headless --audio-driver Dummy --path "C:\Users\Murad\Documents\Projects\qiStudios" --check-only -s $f 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0 -or $out -match "SCRIPT ERROR|Parse Error|ERROR:") { Write-Output "FAIL $f"; Write-Output $out; $fail = 1 } else { Write-Output "OK $f" }
}
exit $fail
