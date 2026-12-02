@echo off
setlocal
cd /d "%~dp0"
REM Mitigate third-party Vulkan overlays (Steam/OBS/RTSS) on Windows
set "DISABLE_VK_LAYER_VALVE_STEAM_OVERLAY_1=1"
set "ENABLE_VK_LAYER_VALVE_STEAM_OVERLAY_1=0"
set "DISABLE_VK_LAYER_ROCKSTAR_SOCIAL_CLUB_1=1"
set "OBS_VKCAPTURE=0"
set "RIVATUNER_DISABLE=1"
set "DXVK_HUD=0"

set "GAME_EXE=%~dp0build\ProtocolBoilermaker.exe"
if not exist "%GAME_EXE%" (
    echo [ERROR] Missing standalone executable: build\ProtocolBoilermaker.exe
    exit /b 1
)
"%GAME_EXE%" %*
exit /b %ERRORLEVEL%
