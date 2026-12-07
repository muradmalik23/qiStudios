@echo off
setlocal DisableDelayedExpansion
cd /d "%~dp0"
REM BOILER DOWN - host a LAN co-op game (windowed). Friends run run_lan_join.bat with your IP.
REM First time on this PC? Run run_lan_firewall_allow.bat once (it asks for administrator rights).
set "DISABLE_VK_LAYER_VALVE_STEAM_OVERLAY_1=1"
set "OBS_VKCAPTURE=0"

set "GODOT_EXE=%~dp0.tools\godot\Godot_v4.6.3-stable_win64.exe"
if not exist "%GODOT_EXE%" (
    echo [ERROR] Missing Godot: .tools\godot\Godot_v4.6.3-stable_win64.exe
    pause
    exit /b 1
)

set "PNAME="
set /p "PNAME=Your player name [%USERNAME%]: "
REM Sanitize in PowerShell (reads the env var, so quotes / ampersands / carets cannot break cmd):
REM keep letters, digits, space, _ . - ; max 16 chars; fall back to the Windows user name, then "Player".
set "SAFE_NAME="
for /f "usebackq delims=" %%N in (`powershell -NoProfile -Command "$n = $env:PNAME; if (-not $n) { $n = $env:USERNAME }; $n = (($n.ToCharArray() | Where-Object { $_ -match '[A-Za-z0-9 _.-]' }) -join '').Trim(); if ($n.Length -gt 16) { $n = $n.Substring(0,16).Trim() }; if (-not $n) { $n = 'Player' }; $n"`) do set "SAFE_NAME=%%N"
if not defined SAFE_NAME set "SAFE_NAME=Player"
set "PNAME="

echo.
echo Your LAN IPv4 address(es) - give one of these to your friends:
for /f "tokens=2 delims=:" %%A in ('ipconfig ^| findstr /R /C:"IPv4"') do echo    %%A
echo Game port: UDP 24565   (LAN discovery: UDP 24566)
echo.
echo Starting host as "%SAFE_NAME%" ...
start "" "%GODOT_EXE%" --path "%~dp0." res://net/NetBoot.tscn -- --host "--name=%SAFE_NAME%"
exit /b 0
