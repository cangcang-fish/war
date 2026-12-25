@echo off
setlocal
cd /d "%~dp0"
set "ENGINE=%CD%\.work\godot441\Godot_v4.4.1-stable_win64.exe"
if not exist "%ENGINE%" set "ENGINE=godot.exe"
if not exist "game\.godot\imported" "%ENGINE%" --headless --path game --import
start "" "%ENGINE%" --path "%CD%\game"
endlocal
