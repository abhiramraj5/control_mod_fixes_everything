<#
.SYNOPSIS
    Applies or restores Windows-level stability fixes for Control & Control Ultimate Edition.
.DESCRIPTION
    Author: razzprime23
    1. Disables Control Flow Guard (CFG) per-executable ONLY for Control_DX12.exe and Control_DX11.exe
       (community / PCGamingWiki fix for DX12 stutters without weakening system-wide CFG).
    2. Optionally disables Windows Multiplane Overlay (MPO) via HKLM\...\Dwm\OverlayTestMode=5
       (prevents LiveKernelEvent 1b8 / overlay black screens on affected Windows 10/11 displays).
#>
[CmdletBinding()]
param(
    [string]$InstallDir = '',
    [switch]$Restore,
    [switch]$AutoApplyAll,
    [switch]$NoPause
)

$ErrorActionPreference = 'Stop'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "[!] Administrator privileges are required for Windows CFG / DWM Registry tweaks." -ForegroundColor Yellow
    $argList = "-NoProfile -ExecutionPolicy Bypass -File `"$($MyInvocation.MyCommand.Path)`""
    if ($InstallDir) { $argList += " -InstallDir `"$InstallDir`"" }
    if ($Restore) { $argList += " -Restore" }
    if ($AutoApplyAll) { $argList += " -AutoApplyAll" }
    if ($NoPause) { $argList += " -NoPause" }
    Start-Process powershell -Verb RunAs -ArgumentList $argList
    exit 0
}

$dwmPath = "HKLM:\SOFTWARE\Microsoft\Windows\Dwm"
$hasProcMitigation = ($null -ne (Get-Command Set-ProcessMitigation -ErrorAction SilentlyContinue))

if ($Restore) {
    Write-Host "Restoring Windows Exploit Protection & MPO defaults..." -ForegroundColor Cyan
    if ($hasProcMitigation) {
        foreach ($exe in @('Control_DX12.exe', 'Control_DX11.exe')) {
            try {
                Set-ProcessMitigation -Name $exe -Reset -ErrorAction SilentlyContinue
                Write-Host "[OK] Reset Exploit Protection for $exe" -ForegroundColor Green
            } catch {
                Write-Host "[!] Could not reset Exploit Protection for $exe`: $($_.Exception.Message)" -ForegroundColor Yellow
            }
        }
    } else {
        Write-Host "[!] Set-ProcessMitigation cmdlet unavailable on this Windows build; skipping CFG reset." -ForegroundColor Yellow
    }
    if (Test-Path $dwmPath) {
        Remove-ItemProperty -Path $dwmPath -Name OverlayTestMode -ErrorAction SilentlyContinue
        Write-Host "[OK] Removed OverlayTestMode (Windows MPO restored to default; reboot to apply)." -ForegroundColor Green
    }
    if (-not $NoPause) { Read-Host "Press Enter to close" }
    exit 0
}

Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "  Control - Windows Stability Tweaks (Admin)" -ForegroundColor White
Write-Host "==================================================================" -ForegroundColor Cyan

# 1. Disable CFG only for Control executables
if ($hasProcMitigation) {
    foreach ($exe in @('Control_DX12.exe', 'Control_DX11.exe')) {
        try {
            Set-ProcessMitigation -Name $exe -Disable CFG
            Write-Host "[OK] Disabled Control Flow Guard (CFG) for $exe (fixes DX12 stutter)." -ForegroundColor Green
        } catch {
            Write-Host "[!] Could not update CFG for $exe`: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }
} else {
    Write-Host "[!] Windows Defender Exploit Protection cmdlet (Set-ProcessMitigation) is not available." -ForegroundColor Yellow
    Write-Host "    You can still disable CFG manually via Windows Security -> Exploit Protection." -ForegroundColor Gray
}

# 2. Optional Windows MPO disable (OverlayTestMode = 5)
$applyMpo = $AutoApplyAll
if (-not $AutoApplyAll) {
    Write-Host ""
    Write-Host "Windows Multiplane Overlay (MPO) fix (OverlayTestMode = 5):" -ForegroundColor Yellow
    Write-Host "  Recommended if you get sudden black screens (LiveKernelEvent 1b8) with"
    Write-Host "  GPU Overlays (NVIDIA Alt+Z / AMD / Discord) or hybrid laptop display switching."
    $ans = Read-Host "Apply Windows MPO fix (requires reboot to take effect)? [Y/N]"
    $applyMpo = ($ans -match '^[Yy]')
}

if ($applyMpo) {
    if (-not (Test-Path $dwmPath)) { New-Item -Path $dwmPath -Force | Out-Null }
    New-ItemProperty -Path $dwmPath -Name OverlayTestMode -Value 5 -PropertyType DWord -Force | Out-Null
    Write-Host "[OK] Set HKLM:\SOFTWARE\Microsoft\Windows\Dwm\OverlayTestMode = 5 (reboot once to activate)." -ForegroundColor Green
} else {
    Write-Host "[Skipped] Windows MPO left at default." -ForegroundColor Gray
}

Write-Host ""
Write-Host "Done! Changes are 100% reversible using '2-Restore Original Settings.bat'." -ForegroundColor Cyan
if (-not $NoPause) { Read-Host "Press Enter to close" }
