@echo off
title Codex - Fen Guang Jian Ying
set "PROJ=D:\·Ö¹â½£Ó°"
cd /d "%PROJ%"

where codex >nul 2>&1
if errorlevel 1 goto no_codex

rem Codex is a Rust binary: it reads HTTPS_PROXY, not the Windows system proxy.
"%SystemRoot%\System32\netstat.exe" -ano | "%SystemRoot%\System32\findstr.exe" ":7897" >nul 2>&1
if errorlevel 1 goto proxy_off
set "HTTPS_PROXY=http://127.0.0.1:7897"
set "HTTP_PROXY=http://127.0.0.1:7897"
set "ALL_PROXY=http://127.0.0.1:7897"
set "NO_PROXY=127.0.0.1,localhost,::1"
set "PROXY_NOTE=127.0.0.1:7897 (Clash)"
goto ready

:proxy_off
set "PROXY_NOTE=none - start Clash if login fails"

:ready
echo.
echo   Project : %PROJ%
echo   Engine  : D:\Godot\Godot_v4.7.2-stable_win64_console.exe
echo   Proxy   : %PROXY_NOTE%
echo   Rules   : AGENTS.md (read automatically)
echo   Gate    : 29 smoke tests must pass before done
echo   Test    : double-click ÅÜÃ°ÑÌ²âÊÔ.bat anytime
echo.
echo   First run: type /login inside Codex, choose ChatGPT account.
echo.
codex --cd "%PROJ%" --sandbox workspace-write --ask-for-approval on-request --add-dir "%APPDATA%\Godot"

echo.
echo   Codex exited. Press any key to close.
pause >nul
exit

:no_codex
echo.
echo   [!] codex not found in PATH.
echo       Install: npm install -g @openai/codex
echo.
pause
exit /b 1
