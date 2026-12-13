@echo off
rem Builds the web version of the app and copies it into the backend (served at /app/). See tool\build-web.ps1.
rem   build-web.bat       release build (release.json), for the deployed server
rem   build-web.bat dev   laptop test with dev login, then open http://127.0.0.1:8080/app/
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tool\build-web.ps1" %1
pause
