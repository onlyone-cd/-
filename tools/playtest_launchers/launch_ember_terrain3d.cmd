@echo off
python -X utf8 "%~dp0..\ember_map\run_terrain3d_preview.py" %*
if errorlevel 1 pause
