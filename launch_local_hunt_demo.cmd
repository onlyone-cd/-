@echo off
python -X utf8 "%~dp0tools\a1_freeport\check_playable.py" "D:\Godot\Godot_v4.7.2-stable_win64_console.exe" "%~dp0.local\raiderz_conversion\a1_map" --solo --open --predict --growth --bow --books --trial --field --plains --hunt-demo --source-monster-stats --plains-source-quest --early-guide %*
if errorlevel 1 pause
