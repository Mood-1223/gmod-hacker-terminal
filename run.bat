@echo off
cd /d "%~dp0"
if not exist .venv\Scripts\python.exe (
    python -m venv .venv || goto end
)
.venv\Scripts\python.exe -c "import aiohttp" 2>nul || .venv\Scripts\python.exe -m pip install -r bridge\requirements.txt
.venv\Scripts\python.exe -m bridge.server
:end
pause
