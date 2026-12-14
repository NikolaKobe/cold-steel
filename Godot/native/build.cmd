@echo off
setlocal
pushd "%~dp0" || exit /b 1
if /i "%VSCMD_ARG_TGT_ARCH%"=="x64" goto compile
set "finder=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if not exist "%finder%" goto missing
for /f "usebackq tokens=*" %%i in (`"%finder%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "vsroot=%%i"
if not defined vsroot goto missing
call "%vsroot%\Common7\Tools\VsDevCmd.bat" -arch=x64 || goto failed
:compile
if not exist out mkdir out
cl /nologo /LD /MT /O2 /EHsc /utf-8 /std:c++17 /Isrc /Foout\ bridge.cpp src\game\*.cpp src\render\*.cpp src\view\*.cpp src\platform\Input.cpp /Fe:..\corridor.dll || goto failed
if /i not "%~1"=="test" goto done
for %%t in (door_test swing_test) do (
  cl /nologo /MT /EHsc /utf-8 /std:c++17 /Isrc /Foout\ src\tests\%%t.cpp out\World.obj out\Combat.obj out\Effects.obj out\Enemies.obj out\Items.obj out\Level.obj out\Player.obj out\Weapon.obj out\Input.obj out\Themes.obj out\Renderer.obj out\Framebuffer.obj out\Hud.obj out\PixelFont.obj out\font_glyphs.obj /Fe:out\%%t.exe || goto failed
  out\%%t.exe || goto failed
)
:done
popd
exit /b 0
:missing
echo Install Visual Studio C++ x64 tools or use an x64 Developer Command Prompt.
:failed
popd
exit /b 1
