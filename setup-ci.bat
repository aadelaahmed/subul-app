@echo off
rem GitHub runs .github\workflows\ci.yml on every push. Run this once in a fresh clone or before the
rem first push, to put ci\ci.yml there (the copy in ci\ is the one to edit).
cd /d "%~dp0"
if not exist ".github\workflows" mkdir ".github\workflows"
copy /y "ci\ci.yml" ".github\workflows\ci.yml" >nul
echo Copied ci\ci.yml to .github\workflows\ci.yml
pause
