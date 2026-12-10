@echo off
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8
cd /d "%~dp0"

rem Prefer the Python entry point: it avoids cp1251 console errors in kathara.exe.
python -m kathara lstart %*
if errorlevel 1 kathara lstart %*

pause
