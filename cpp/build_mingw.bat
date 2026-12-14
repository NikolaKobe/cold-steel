@echo off
chcp 65001 >nul 2>nul
setlocal
cd /d "%~dp0"
where g++ >nul 2>nul
if errorlevel 1 (
    echo [错误] 没有检测到 g++
    echo 请安装 MSYS2: https://www.msys2.org/
    echo 装完在 MSYS2 终端执行: pacman -S mingw-w64-x86_64-gcc
    echo 然后把 C:\msys64\mingw64\bin 加进系统 PATH
    pause
    exit /b 1
)
echo 正在编译（大约 20-40 秒）...
g++ -mwindows -std=c++17 -O2 -Isrc -o coldsteel.exe src\main.cpp src\core\*.cpp src\render\*.cpp src\platform\*.cpp src\game\*.cpp src\view\*.cpp -lgdi32 -lwinmm -luser32 -static -static-libgcc -static-libstdc++
if errorlevel 1 (
    echo.
    echo [失败] 编译出错，请把上面的报错发给我
    pause
    exit /b 1
)
echo.
echo 完成：coldsteel.exe
pause
