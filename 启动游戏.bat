@echo off
title Fen Guang Jian Ying - Dev
set "GD=D:\Godot\Godot_v4.7.2-stable_win64.exe"
set "PROJ=%~dp0godot"

if not exist "%GD%" goto no_godot
if not exist "%PROJ%\project.godot" goto no_proj

start "" "%GD%" --path "%PROJ%"
exit

:no_godot
echo   [!] Godot not found:/r/necho       %GD%
pause
exit /b 1

:no_proj
echo   [!] Project not found:/r/necho       %PROJ%\project.godot
pause
exit /b 1
