@echo off
rem Builds dist\subul-<version>.apk to share with testers (WhatsApp). See tool\build-apk.ps1.
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tool\build-apk.ps1"
pause
