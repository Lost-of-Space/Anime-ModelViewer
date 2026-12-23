@echo off
if exist "%~dp0.tools\Godot.exe" (
    start "" "%~dp0.tools\Godot.exe" --path "%~dp0."
) else (
    godot --path "%~dp0."
    if errorlevel 1 pause
)
