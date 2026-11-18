@echo off
title Smoke Test - Fen Guang Jian Ying
set "GD=D:\Godot\Godot_v4.7.2-stable_win64_console.exe"
set "PRJ=D:\�ֹ⽣Ӱ\godot"
echo.
echo   Running 29 smoke tests ...
echo.
"%GD%" --path "%PRJ%" --headless -- --test
echo.
echo   Done. Expect: 29 passed, 0 failed
pause
