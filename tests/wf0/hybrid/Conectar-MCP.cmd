@echo off
setlocal
cd /d "%~dp0"
set "WF_PASS=tunnel-only"
echo Solo para datos ficticios. Comparte el puerto 8766 temporalmente por Cloudflare.
echo La ruta privada del panel funciona como credencial. No la pegues en chats.
choice /C SN /M "Abrir el tunel hasta cerrar esta ventana"
if errorlevel 2 exit /b 0
docker compose --profile remote run --rm --no-deps tunnel
pause
