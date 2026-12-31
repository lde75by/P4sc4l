@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-HomeIcon.ps1"
set "RESULT=%ERRORLEVEL%"
pause
exit /b %RESULT%
