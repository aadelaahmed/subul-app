@echo off
rem Installs Flutter if needed, then analyzes and tests the app. See tool\flutter-check.ps1.
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tool\flutter-check.ps1" -App "%~dp0."
