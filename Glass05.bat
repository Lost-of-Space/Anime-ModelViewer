@echo off
if exist "%~dp0.tools\Godot.exe" (
    start "" "%~dp0.tools\Godot.exe" --path "%~dp0." res://living/glass.tscn
) else (
    godot --path "%~dp0." res://living/glass.tscn
)
