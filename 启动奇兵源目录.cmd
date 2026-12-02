@echo off
cd /d "%~dp0"
python "tools\raiderz\open_maintenance_catalog.py"
if errorlevel 1 pause
