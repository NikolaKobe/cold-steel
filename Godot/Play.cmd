@echo off
setlocal
pushd "%~dp0" || exit /b 1
if not defined GODOT_EXE set "GODOT_EXE=godot"
if /i "%~1"=="test" goto test
if not exist corridor.dll call native\build.cmd || goto failed
call :prepare || goto failed
"%GODOT_EXE%" --path .
goto finish
:test
call native\build.cmd test || goto failed
call :prepare || goto failed
"%GODOT_EXE%" --headless --path . -- --smoke
:finish
set "rc=%errorlevel%"
popd
exit /b %rc%
:prepare
if exist .godot\extension_list.cfg exit /b 0
if not exist .godot mkdir .godot
> .godot\extension_list.cfg echo res://corridor.gdextension
exit /b %errorlevel%
:failed
popd
exit /b 1
