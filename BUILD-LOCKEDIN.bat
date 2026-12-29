@echo off
setlocal
cd /d "%~dp0"
echo ================================================
echo             LOCKEDIN ANDROID BUILDER
echo ================================================
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0build-apk.ps1"
echo.
pause
