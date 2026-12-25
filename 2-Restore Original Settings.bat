@echo off
title Control Fix Pack - Restore Original Settings
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\ControlFixToolkit.ps1" -Mode Restore -NoPause
echo.
choice /C YN /M "Also revert ALL Windows tweaks (CFG, MPO, TDR, GameDVR, Defender & Nahimic/audio services - Admin)?"
if errorlevel 2 goto skipwin
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Apply-WindowsTweaks.ps1" -Restore -NoPause
goto done
:skipwin
echo [Note] You can still check status or restore Nahimic/audio services anytime via:
echo        "3-Apply Windows Stability Tweaks (Admin).bat" -^> [2] Status, [3] Restore Audio, [4] Restore ALL.
:done
pause
