@echo off
setlocal
pushd "%~dp0" || exit /b 1
if not defined GODOT_EXE set "GODOT_EXE=godot"
"%GODOT_EXE%" --headless --path . --import
if errorlevel 1 goto finish
if /i "%~1"=="test" goto test
"%GODOT_EXE%" --path .
goto finish
:test
"%GODOT_EXE%" --headless --path . --script res://tests/migration_smoke.gd
:finish
set "rc=%errorlevel%"
popd
exit /b %rc%
