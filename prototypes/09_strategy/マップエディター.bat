@echo off
set "GODOT=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
  echo Godot 4.7.2 was not found:
  echo %GODOT%
  pause
  exit /b 1
)
if not exist "%~dp0.godot\extension_list.cfg" (
  echo Preparing map editor assets...
  "%GODOT%" --headless --path "%~dp0." --import
  if errorlevel 1 (
    echo Asset import failed.
    pause
    exit /b 1
  )
)
start "" "%GODOT%" --path "%~dp0." res://scenes/editor.tscn
