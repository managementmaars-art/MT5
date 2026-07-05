@echo off
REM Restart the MAARS AI proxy (use after the proxy code changes).
REM Kills only the proxy's python process, then relaunches it hidden.
powershell -NoProfile -Command "Get-CimInstance Win32_Process -Filter \"Name='python.exe'\" | Where-Object { $_.CommandLine -like '*maars_ai_proxy*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }"
timeout /t 1 /nobreak >nul
wscript "%~dp0start_maars_proxy.vbs"
echo MAARS proxy restarted (running hidden). Logs: MAARS_Logs\maars_proxy.log
timeout /t 2 /nobreak >nul
