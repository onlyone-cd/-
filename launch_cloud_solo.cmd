@echo off
call "%~dp0launch_cloud_playtest.cmd" --role test_a
exit /b %ERRORLEVEL%
