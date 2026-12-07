@echo off
setlocal DisableDelayedExpansion
cd /d "%~dp0"
REM BOILER DOWN - join a LAN co-op game (windowed). Ask the host for the IP shown by run_lan_host.bat.
set "DISABLE_VK_LAYER_VALVE_STEAM_OVERLAY_1=1"
set "OBS_VKCAPTURE=0"

set "GODOT_EXE=%~dp0.tools\godot\Godot_v4.6.3-stable_win64.exe"
if not exist "%GODOT_EXE%" (
    echo [ERROR] Missing Godot: .tools\godot\Godot_v4.6.3-stable_win64.exe
    pause
    exit /b 1
)

set "HOSTIP="
set /p "HOSTIP=Host IP address [127.0.0.1]: "
set "PNAME="
set /p "PNAME=Your player name [%USERNAME%]: "

REM Sanitize in PowerShell (reads env vars, so quotes / ampersands / carets cannot break cmd).
REM IP/host: keep letters, digits, . : - (optional ip:port); default 127.0.0.1.
set "SAFE_IP="
for /f "usebackq delims=" %%I in (`powershell -NoProfile -Command "$h = (($env:HOSTIP + '').ToCharArray() | Where-Object { $_ -match '[A-Za-z0-9.:-]' }) -join ''; if ($h.Length -gt 64) { $h = $h.Substring(0,64) }; if (-not $h) { $h = '127.0.0.1' }; $h"`) do set "SAFE_IP=%%I"
if not defined SAFE_IP set "SAFE_IP=127.0.0.1"
REM Name: letters, digits, space, _ . - ; max 16; default Windows user name, then "Player".
set "SAFE_NAME="
for /f "usebackq delims=" %%N in (`powershell -NoProfile -Command "$n = $env:PNAME; if (-not $n) { $n = $env:USERNAME }; $n = (($n.ToCharArray() | Where-Object { $_ -match '[A-Za-z0-9 _.-]' }) -join '').Trim(); if ($n.Length -gt 16) { $n = $n.Substring(0,16).Trim() }; if (-not $n) { $n = 'Player' }; $n"`) do set "SAFE_NAME=%%N"
if not defined SAFE_NAME set "SAFE_NAME=Player"
set "PNAME="
set "HOSTIP="

echo.
echo Joining %SAFE_IP% (UDP 24565) as "%SAFE_NAME%" ...
echo (If it cannot connect: same Wi-Fi/LAN? Host ran run_lan_firewall_allow.bat? Network set to Private?)
start "" "%GODOT_EXE%" --path "%~dp0." res://net/NetBoot.tscn -- "--join=%SAFE_IP%" "--name=%SAFE_NAME%"
exit /b 0
