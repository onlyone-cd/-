@echo off
choice /C MF /N /M "Choose a hunter: [M] Male  [F] Female"
if errorlevel 255 exit /b 1
if errorlevel 2 (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\tools\a2_character\launch_bow_190540.ps1" -Female
) else (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\tools\a2_character\launch_bow_190540.ps1"
)
if errorlevel 1 pause
