@echo off
chcp 65001 >nul 2>nul
setlocal
cd /d "%~dp0"
set LOG=build_log.txt
echo === Cold Steel 构建日志 === > "%LOG%"
echo 工作目录: %CD% >> "%LOG%"

if not exist "src\main.cpp" (
    echo [错误] 当前目录没有 src\main.cpp
    echo 请先解压压缩包，再在解压出来的文件夹里双击 build.bat
    pause
    exit /b 1
)

where cmake >nul 2>nul
if errorlevel 1 (
    echo [错误] 没有检测到 CMake
    echo.
    echo 办法一：装 CMake  https://cmake.org/download/  安装时勾选 Add CMake to PATH
    echo 办法二：装了 MinGW/MSYS2 的话，改用 build_mingw.bat
    pause
    exit /b 1
)

echo [1/2] 配置工程...
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release >> "%LOG%" 2>&1
if errorlevel 1 goto fail

echo [2/2] 编译...
cmake --build build --config Release >> "%LOG%" 2>&1
if errorlevel 1 goto fail

echo.
echo 构建成功。
if exist "build\Release\coldsteel.exe" echo   可执行文件: build\Release\coldsteel.exe
if exist "build\coldsteel.exe"         echo   可执行文件: build\coldsteel.exe
echo   也可以直接双击 run.bat 启动。
pause
exit /b 0

:fail
echo.
echo [失败] 构建没通过，完整日志在 %LOG%
echo ---------- 日志末尾 ----------
powershell -NoProfile -Command "Get-Content '%LOG%' -Tail 25"
echo ------------------------------
pause
exit /b 1
