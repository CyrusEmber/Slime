@echo off
setlocal
if defined SLIME_PYTHON goto run
if exist "%~dp0.venv\Scripts\python.exe" set "SLIME_PYTHON=%~dp0.venv\Scripts\python.exe"
rem Ignore Microsoft Store aliases, as in verify.ps1.
for /f "delims=" %%P in ('where.exe $PATH:python.exe 2^>nul ^| findstr.exe /i /v /l /c:"\Microsoft\WindowsApps"') do (
    if not defined SLIME_PYTHON set "SLIME_PYTHON=%%P"
)
if not defined SLIME_PYTHON set "SLIME_PYTHON=%USERPROFILE%\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe"

:run
if not exist "%SLIME_PYTHON%" (
    echo Set SLIME_PYTHON to the full path of Python 3.11+ with NumPy and Pillow.
    pause
    exit /b 1
)
"%SLIME_PYTHON%" -B "%~dp0tools\model_board.py"
if errorlevel 1 (
    pause
    exit /b 1
)
