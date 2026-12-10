@echo off
setlocal
set "islet_engine=E:\Godot\Godot_v4.7.2-stable_mono_win64.exe"
if exist "%islet_engine%" goto launch
for %%G in (godot.exe) do set "islet_engine=%%~$PATH:G"
if defined islet_engine goto launch
echo To play, open the Slime project in Godot 4.7.2 and press F5.
pause
exit /b 1
:launch
start "" "%islet_engine%" --main-pack "%~dp0Slime-Islet.pck"
