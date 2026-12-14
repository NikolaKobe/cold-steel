@echo off
chcp 65001 >nul 2>nul
cd /d "%~dp0"
if exist "build\Release\coldsteel.exe" (
    start "" "build\Release\coldsteel.exe"
    exit /b 0
)
if exist "build\coldsteel.exe" (
    start "" "build\coldsteel.exe"
    exit /b 0
)
if exist "coldsteel.exe" (
    start "" "coldsteel.exe"
    exit /b 0
)
echo 还没有编译。先运行 build.bat（或 build_mingw.bat）。
pause
