@echo off
rem Builds dist\subul-<version>.aab for Google Play (see tool\build-release.ps1).
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tool\build-release.ps1"
pause
