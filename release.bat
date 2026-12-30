@echo off
setlocal
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\bump_and_release.ps1" %*
exit /b %ERRORLEVEL%
