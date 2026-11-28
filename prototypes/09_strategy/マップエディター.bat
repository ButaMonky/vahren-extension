@echo off
set "GODOT=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
  echo Godot 4.7.2 was not found:
  echo %GODOT%
  pause
  exit /b 1
)
rem Re-import when the repository was updated (new scripts/classes must be registered).
set "HEAD="
set "LAST="
for /f "delims=" %%h in ('git -C "%~dp0." rev-parse HEAD 2^>nul') do set "HEAD=%%h"
if exist "%~dp0.godot\last_import_head.txt" set /p LAST=<"%~dp0.godot\last_import_head.txt"
set "NEED=0"
if not exist "%~dp0.godot\extension_list.cfg" set "NEED=1"
if "%HEAD%"=="" set "NEED=1"
if not "%HEAD%"=="%LAST%" set "NEED=1"
if "%NEED%"=="1" (
  echo Preparing map editor assets...
  "%GODOT%" --headless --path "%~dp0." --import
  if errorlevel 1 (
    echo Asset import failed.
    pause
    exit /b 1
  )
  if not "%HEAD%"=="" (echo %HEAD%)>"%~dp0.godot\last_import_head.txt"
)
start "" "%GODOT%" --path "%~dp0." res://scenes/editor.tscn
