param([string]$List) ; $Scripts = $List -split ";"
$root = "C:\Users\Murad\Documents\Projects\qiStudios"
Set-Location $root
$godot = ".tools\godot\Godot_v4.6.3-stable_win64_console.exe"
New-Item -ItemType Directory -Force build/logs/foundation | Out-Null
foreach ($s in $Scripts) {
  $name = ($s -replace '[/:\\\.]','_')
  $log = "build/logs/foundation/check_$name.log"
  & $godot --headless --audio-driver Dummy --path . --check-only -s $s *> $log
  $code = $LASTEXITCODE
  $errs = Select-String -Path $log -Pattern 'SCRIPT ERROR|Parse Error|ERROR' | Select-Object -First 12
  "=== $s exit=$code"
  $errs | % { $_.Line }
}
