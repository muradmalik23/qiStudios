@echo off
setlocal DisableDelayedExpansion
cd /d "%~dp0"
REM BOILER DOWN - allow LAN co-op through Windows Defender Firewall (inbound UDP 24565-24566).
REM Needs administrator rights; this script re-launches itself elevated (UAC prompt).

net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Requesting administrator rights...
    REM Path goes through an env var so apostrophes / spaces / ampersands in the folder name are safe.
    set "BD_SELF=%~f0"
    powershell -NoProfile -ExecutionPolicy Bypass -Command "try { Start-Process -FilePath $env:BD_SELF -Verb RunAs -ErrorAction Stop; exit 0 } catch { exit 1 }"
    if errorlevel 1 (
        echo [ERROR] Could not elevate. Right-click run_lan_firewall_allow.bat and choose "Run as administrator".
        pause
        exit /b 1
    )
    exit /b 0
)

set "BD_EXE1=%~dp0.tools\godot\Godot_v4.6.3-stable_win64.exe"
set "BD_EXE2=%~dp0.tools\godot\Godot_v4.6.3-stable_win64_console.exe"
set "BD_EXE3=%~dp0build\ProtocolBoilermaker.exe"

echo Removing old BOILER DOWN rules (if any)...
netsh advfirewall firewall delete rule name="BOILER DOWN LAN (Godot)" >nul 2>&1
netsh advfirewall firewall delete rule name="BOILER DOWN LAN (Godot console)" >nul 2>&1
netsh advfirewall firewall delete rule name="BOILER DOWN LAN (game exe)" >nul 2>&1

echo.
echo Checking for Windows' auto-created BLOCK rules for these programs (they override allow rules)...
REM When you click "Cancel" on the first-run firewall popup, Windows silently adds inbound Block rules
REM for that exe (often named after the exe). We list and delete inbound Block rules whose program is
REM one of our exes or any Godot_v4*.exe.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$targets = @($env:BD_EXE1, $env:BD_EXE2, $env:BD_EXE3) | ForEach-Object { $_.ToLowerInvariant() }; $found = 0; Get-NetFirewallApplicationFilter -ErrorAction SilentlyContinue | Where-Object { $_.Program -and (($targets -contains $_.Program.ToLowerInvariant()) -or ($_.Program -like '*Godot_v4*') -or ($_.Program -like '*ProtocolBoilermaker*')) } | ForEach-Object { $_ | Get-NetFirewallRule -ErrorAction SilentlyContinue } | Where-Object { $_.Direction -eq 'Inbound' -and $_.Action -eq 'Block' } | ForEach-Object { $found++; Write-Host ('   removing BLOCK rule: ' + $_.DisplayName + '  [' + $_.Profile + ']'); try { Remove-NetFirewallRule -Name $_.Name -ErrorAction Stop } catch { Write-Host ('   [WARN] could not remove: ' + $_.Exception.Message) } }; if ($found -eq 0) { Write-Host '   none found.' }"

echo.
echo Adding inbound UDP 24565-24566 allow rules (Private + Domain profiles)...
if exist "%BD_EXE1%" netsh advfirewall firewall add rule name="BOILER DOWN LAN (Godot)" dir=in action=allow protocol=UDP localport=24565-24566 program="%BD_EXE1%" profile=private,domain enable=yes
if exist "%BD_EXE2%" netsh advfirewall firewall add rule name="BOILER DOWN LAN (Godot console)" dir=in action=allow protocol=UDP localport=24565-24566 program="%BD_EXE2%" profile=private,domain enable=yes
if exist "%BD_EXE3%" netsh advfirewall firewall add rule name="BOILER DOWN LAN (game exe)" dir=in action=allow protocol=UDP localport=24565-24566 program="%BD_EXE3%" profile=private,domain enable=yes

echo.
echo Done. Rules apply to the Private and Domain network profiles only.
echo IMPORTANT: your Wi-Fi/Ethernet network must be set to "Private" (not "Public"):
echo    Settings ^> Network ^& internet ^> Wi-Fi (or Ethernet) ^> your network ^> Network profile type: Private
echo Current profile(s):
powershell -NoProfile -Command "Get-NetConnectionProfile | Format-Table Name,InterfaceAlias,NetworkCategory -AutoSize"
echo If a network shows "Public", switch it to Private (or run, as admin:
echo    powershell -Command "Set-NetConnectionProfile -InterfaceAlias 'Wi-Fi' -NetworkCategory Private"  ).
echo Note: campus/eduroam Wi-Fi usually blocks player-to-player traffic; use a home router or phone hotspot.
pause
exit /b 0
