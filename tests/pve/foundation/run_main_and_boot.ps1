Set-Location C:\Users\Murad\Documents\Projects\qiStudios
$log = "build/logs/foundation/main_scene_boot.log"
& .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . --quit-after 300 *> $log
"main_scene exit=$LASTEXITCODE"
Select-String -Path $log -Pattern 'SCRIPT ERROR|Parse Error|Failed to load' | Select-Object -First 15 | % { $_.Line }
powershell -File tests/pve/foundation/run_boot_test.ps1 -Log build/logs/foundation/boot_test.log
"wrapper_exit=$LASTEXITCODE"
