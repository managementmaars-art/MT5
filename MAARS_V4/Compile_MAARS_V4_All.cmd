@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Compile_MAARS_V4_All.ps1"
set BUILD_EXIT=%ERRORLEVEL%
echo.
if "%BUILD_EXIT%"=="0" (
  echo MAARS V4 full build succeeded. MT5 has been refreshed.
) else (
  echo MAARS V4 full build failed.
  echo.
  pause
)
exit /b %BUILD_EXIT%
