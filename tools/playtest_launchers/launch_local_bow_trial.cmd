@echo off
choice /C MF /N /M "Choose a hunter: [M] Male  [F] Female"
if errorlevel 255 exit /b 1
set "BOW_TRIAL_FEMALE="
if errorlevel 2 set "BOW_TRIAL_FEMALE=--female"
python -X utf8 "%~dp0..\..\tools\a1_freeport\check_playable.py" "D:\Godot\Godot_v4.7.2-stable_win64_console.exe" "%~dp0..\..\.local\raiderz_conversion\a1_map" --solo --open --predict --growth --bow --books --trial --field --bow-trial %BOW_TRIAL_FEMALE%
if errorlevel 1 pause
