@echo off
title Control Ultimate Edition - 1-Click Fix Pack
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\ControlFixToolkit.ps1" -Mode Menu
if errorlevel 1 pause
