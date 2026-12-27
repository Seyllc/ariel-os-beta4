@echo off
setlocal
cd /d "%~dp0"
docker info >nul 2>&1
if errorlevel 1 (
 echo Abre Docker Desktop en modo Linux y vuelve a intentarlo.
 pause
 exit /b 1
)
docker compose ls --format json | findstr /i "wf0-hybrid-077" >nul
if not errorlevel 1 (
 echo Laboratorio existente. Si no responde, usa Detener.cmd antes de reiniciar.
 start "" http://127.0.0.1:8765/
 exit /b 0
)
for /f %%i in ('powershell -NoProfile -Command "[guid]::NewGuid().ToString()"') do set "WF_PASS=%%i"
if not defined WF_PASS exit /b 1
echo Laboratorio ficticio WF0. El primer arranque descarga las imagenes.
docker compose up --build -d --wait
if errorlevel 1 (
 docker compose logs --tail 20 panel
 pause
 exit /b 1
)
start "" http://127.0.0.1:8765/
echo Al terminar exporta el informe y ejecuta Detener.cmd.
