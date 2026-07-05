@echo off
setlocal
cd /d "%~dp0"
call "%~dp0Compile_MAARS_V4_All.cmd"
exit /b %ERRORLEVEL%
