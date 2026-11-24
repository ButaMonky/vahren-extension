@echo off
setlocal
pushd "%~dp0" || exit /b 1
if not exist "project.godot" goto :incomplete
if not exist "scenes\editor.tscn" goto :incomplete
if not exist "data\maps\grassland_study.json" goto :incomplete
if not exist "bin\libbattle.windows.x86_64.dll" goto :incomplete
set "REL=Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe"
set "GODOT=%LOCALAPPDATA%\%REL%"
if not exist "%GODOT%" set "GODOT=%USERPROFILE%\AppData\Local\%REL%"
if not exist "%GODOT%" (
  echo Godot 4.7.2 could not be found.
  goto :failed
)
if not exist ".godot\extension_list.cfg" goto :import
if exist ".godot\global_script_class_cache.cfg" goto :launch
:import
"%GODOT%" --headless --editor --path . --import
if errorlevel 1 goto :failed
:launch
"%GODOT%" --path . res://scenes/editor.tscn -- map=res://data/maps/grassland_study.json
if errorlevel 1 goto :failed
popd
exit /b 0
:incomplete
echo ZIPを右クリックして「すべて展開」し、展開先のバッチを開いてください。
:failed
pause
popd
exit /b 1
