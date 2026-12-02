@echo off
setlocal
set "PLAYTEST_ROOT=%~dp0"
python -X utf8 "%PLAYTEST_ROOT%tools\a1_freeport\run_cloud_playable.py" "D:\Godot\Godot_v4.7.2-stable_win64_console.exe" "%PLAYTEST_ROOT%.local\raiderz_conversion\a1_map" "%PLAYTEST_ROOT%.local\raiderz_conversion\d1\play-private" %*
set "PLAYTEST_EXIT=%ERRORLEVEL%"
if not "%PLAYTEST_EXIT%"=="0" pause
exit /b %PLAYTEST_EXIT%
