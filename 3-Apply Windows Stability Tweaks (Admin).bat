@echo off
title Control Fix Pack - Windows Stability Tweaks (Admin)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Apply-WindowsTweaks.ps1"
if errorlevel 1 pause
