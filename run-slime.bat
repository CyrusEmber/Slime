@echo off
setlocal
set "editor=%~dp0engine\.build\godot-4.7.2-stable\bin\godot.windows.editor.x86_64.player.mono.exe"

if not exist "%~dp0project.godot" (
    echo Cannot find project.godot next to this launcher.
    goto failed
)
if not exist "%editor%" (
    echo Slime XPBD editor not found. Run .\engine\build.ps1 from PowerShell first.
    goto failed
)

start "" /D "%~dp0." "%editor%" --editor --path . --rendering-driver vulkan
if not errorlevel 1 exit /b 0

:failed
pause
exit /b 1
