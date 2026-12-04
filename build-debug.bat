@echo off
rem Builds a debug APK to check the Android build (see tool\build-debug.ps1).
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tool\build-debug.ps1"
