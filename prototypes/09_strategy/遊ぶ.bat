@echo off
setlocal DisableDelayedExpansion
chcp 65001 >nul
set "GODOT=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
  echo Godot 4.7.2 が見つかりません。
  echo "%GODOT%"
  pause
  exit /b 1
)
pushd "%~dp0." || exit /b 1
call :ready
if not errorlevel 1 goto play

echo 初回起動のため、画像と拡張を準備しています。終わるまでお待ちください。
if not exist ".godot\" mkdir ".godot"
set "LOG=.godot\vahren-play-import.log"
set "INCOMPLETE=.godot\vahren-play-import.failed"
type nul > "%INCOMPLETE%" || goto failed
set "IMPORTER=%GODOT%"
for %%G in ("%GODOT%") do if exist "%%~dpnG_console.exe" set "IMPORTER=%%~dpnG_console.exe"
"%IMPORTER%" --headless --path "%~dp0." --import > "%LOG%" 2>&1
if errorlevel 1 goto failed
findstr /B /L /C:"ERROR:" /C:"SCRIPT ERROR:" "%LOG%" >nul
if not errorlevel 1 goto failed
if errorlevel 2 goto failed
call :check_cache
if errorlevel 1 goto failed
del "%INCOMPLETE%" || goto failed

:play
start "" "%GODOT%" --path "%~dp0."
set "RESULT=%ERRORLEVEL%"
popd
exit /b %RESULT%

:failed
echo 素材を準備できなかったため、ゲームを起動しませんでした。
if exist "%LOG%" type "%LOG%"
echo 準備の記録: "%~dp0%LOG%"
echo 再度実行するか、Godot で project.godot を開いて素材の取り込みを確かめてください。
popd
pause
exit /b 1

:ready
if exist ".godot\vahren-play-import.failed" exit /b 1
:check_cache
findstr /B /L /C:"res://battle.gdextension" ".godot\extension_list.cfg" >nul 2>&1 || exit /b 1
findstr /B /L /C:"res://addons/luaAPI/luaAPI.gdextension" ".godot\extension_list.cfg" >nul 2>&1 || exit /b 1
if not exist ".godot\global_script_class_cache.cfg" exit /b 1
call :check_texture "data\strategy\world.png.import" || exit /b 1
call :check_texture "assets\illustrations\river_gate_twilight.png.import"
exit /b %ERRORLEVEL%

:check_texture
rem 画像が現在参照している変換先を調べ、古いキャッシュで代用しない。
set "TEXTURE="
for /f "tokens=2 delims==" %%T in ('findstr /B /L /C:"path=" "%~1" 2^>nul') do set "TEXTURE=%%~T"
if not defined TEXTURE exit /b 1
set "TEXTURE=%TEXTURE:res://=%"
if not exist "%TEXTURE%" exit /b 1
for %%T in ("%TEXTURE%") do if "%%~zT"=="0" exit /b 1
exit /b 0
