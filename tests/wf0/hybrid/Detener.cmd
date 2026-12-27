@echo off
setlocal
cd /d "%~dp0"
set "WF_PASS=stop"
docker compose --profile remote down --remove-orphans
if errorlevel 1 pause
