@echo off
python -X utf8 "%~dp0..\..\tools\a1_freeport\check_playable.py" "D:\Godot\Godot_v4.7.2-stable_win64_console.exe" "%~dp0..\..\.local\raiderz_conversion\a1_map" --solo --open --predict --growth --bow --books --trial --field --plains --plains-quest-route --plains-inland
if errorlevel 1 pause
