@echo off
"D:\Godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "%~dp0..\ember_map" --import
if errorlevel 1 (
  pause
  exit /b 1
)
"D:\Godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "%~dp0..\ember_map" -- --bake-river
if errorlevel 1 (
  pause
  exit /b 1
)
if "%~1"=="" (
  "D:\Godot\Godot_v4.7.2-stable_win64_console.exe" --path "%~dp0..\ember_map" -- --raiderz-visual
) else (
  "D:\Godot\Godot_v4.7.2-stable_win64_console.exe" --path "%~dp0..\ember_map" %*
)
if errorlevel 1 pause
