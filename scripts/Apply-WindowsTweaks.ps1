<#
.SYNOPSIS
    Applies or restores Windows-level long-session stability fixes for Control & Control Ultimate Edition.
.DESCRIPTION
    Author: razzprime23
    1. Disables Control Flow Guard (CFG) per-executable ONLY for Control_DX12.exe and Control_DX11.exe
       (community / PCGamingWiki fix for DX12 stutters without weakening system-wide CFG).
    2. Optionally disables Windows Multiplane Overlay (MPO) via HKLM\...\Dwm\OverlayTestMode=5
       (prevents LiveKernelEvent 1b8 / overlay black screens on affected Windows 10/11 displays).
    3. Optionally sets GPU TDR Timeout Guard (TdrDelay=10, TdrDdiDelay=10) to prevent 0x887A0006
       DXGI_ERROR_DEVICE_HUNG resets during heavy boss scenes (Anchor/Former/Ashtray Maze) or capture.
    4. Optionally disables Xbox Game Bar / GameDVR background hooks to avoid CoherentGTCore.dll
       0xc0000005 triple-overlay collisions alongside NVIDIA / Steam / Discord overlays.
    5. Optionally adds a reversible Windows Defender exclusion for the Control folder to prevent
       real-time scanning stalls while streaming .rmdp archives across sector transitions.
    6. Detects active Nahimic Audio injector services (which can crash DX12 long sessions) and offers
       optional reversible pausing while keeping Realtek speakers functional.
#>
[CmdletBinding()]
param(
    [string]$InstallDir = '',
    [string]$UserSid = '',
    [switch]$Restore,
    [switch]$AutoApplyAll,
    [switch]$NoPause
)

$ErrorActionPreference = 'Stop'
if (-not $UserSid) {
    try { $UserSid = ([Security.Principal.WindowsIdentity]::GetCurrent()).User.Value } catch {}
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "[!] Administrator privileges are required for Windows CFG / DWM / TDR / Defender tweaks." -ForegroundColor Yellow
    $argList = "-NoProfile -ExecutionPolicy Bypass -File `"$($MyInvocation.MyCommand.Path)`""
    if ($InstallDir) { $argList += " -InstallDir `"$InstallDir`"" }
    if ($UserSid) { $argList += " -UserSid `"$UserSid`"" }
    if ($Restore) { $argList += " -Restore" }
    if ($AutoApplyAll) { $argList += " -AutoApplyAll" }
    if ($NoPause) { $argList += " -NoPause" }
    Start-Process powershell -Verb RunAs -ArgumentList $argList
    exit 0
}

$dwmPath = 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm'
$gfxPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'
$backupPath = 'HKLM:\SOFTWARE\ControlFixToolkit\Backup'
$hasProcMitigation = ($null -ne (Get-Command Set-ProcessMitigation -ErrorAction SilentlyContinue))

function Get-UserHiveRoot {
    param([string]$Sid)
    if ($Sid -and (Test-Path ("Registry::HKEY_USERS\" + $Sid))) {
        return ("Registry::HKEY_USERS\" + $Sid)
    }
    return 'HKCU:'
}

function Find-ControlInstallDirFallback {
    param([string]$Preferred, [string]$UserRoot)
    if ($Preferred -and ((Test-Path (Join-Path $Preferred 'Control_DX12.exe')) -or (Test-Path (Join-Path $Preferred 'Control_DX11.exe')))) {
        return $Preferred
    }
    $cands = New-Object System.Collections.Generic.List[string]
    try {
        $sp = (Get-ItemProperty (Join-Path $UserRoot 'Software\Valve\Steam') -ErrorAction SilentlyContinue).SteamPath
        if ($sp) {
            $sp = $sp -replace '/', '\'
            $cands.Add((Join-Path $sp 'steamapps\common\Control'))
            foreach ($v in @((Join-Path $sp 'steamapps\libraryfolders.vdf'), (Join-Path $sp 'config\libraryfolders.vdf'))) {
                if (Test-Path $v) {
                    foreach ($line in (Get-Content $v -ErrorAction SilentlyContinue)) {
                        if ($line -match '"path"\s+"([^"]+)"') {
                            $cands.Add((Join-Path ($Matches[1] -replace '\\\\', '\') 'steamapps\common\Control'))
                        }
                    }
                }
            }
        }
    } catch {}
    foreach ($d in (Get-PSDrive -PSProvider FileSystem | Select-Object -ExpandProperty Root)) {
        $cands.Add((Join-Path $d 'Program Files (x86)\Steam\steamapps\common\Control'))
        $cands.Add((Join-Path $d 'SteamLibrary\steamapps\common\Control'))
        $cands.Add((Join-Path $d 'Program Files\Epic Games\Control'))
        $cands.Add((Join-Path $d 'GOG Games\Control'))
    }
    foreach ($c in ($cands | Select-Object -Unique)) {
        if ((Test-Path (Join-Path $c 'Control_DX12.exe')) -or (Test-Path (Join-Path $c 'Control_DX11.exe'))) {
            return $c
        }
    }
    return ''
}

function Save-OriginalRegValue {
    param([string]$BackupName, [string]$SourcePath, [string]$SourceValueName)
    if (-not (Test-Path $backupPath)) { New-Item -Path $backupPath -Force | Out-Null }
    $existing = Get-ItemProperty $backupPath -Name $BackupName -ErrorAction SilentlyContinue
    if ($null -ne $existing) { return }
    $val = $null
    try { $val = (Get-ItemProperty $SourcePath -Name $SourceValueName -ErrorAction Stop).$SourceValueName } catch {}
    $stored = if ($null -eq $val) { '__ABSENT__' } else { [string]$val }
    New-ItemProperty -Path $backupPath -Name $BackupName -Value $stored -PropertyType String -Force | Out-Null
}

function Restore-OriginalRegDword {
    param([string]$BackupName, [string]$TargetPath, [string]$TargetValueName, [string]$DisplayLabel)
    if (-not (Test-Path $backupPath)) { return }
    $b = $null
    try { $b = (Get-ItemProperty $backupPath -Name $BackupName -ErrorAction Stop).$BackupName } catch { return }
    if ($b -eq '__ABSENT__') {
        Remove-ItemProperty -Path $TargetPath -Name $TargetValueName -ErrorAction SilentlyContinue
        Write-Host "[OK] Removed $DisplayLabel (restored default absent state)." -ForegroundColor Green
    } else {
        [int]$num = 0
        if ([int]::TryParse($b, [ref]$num)) {
            if (-not (Test-Path $TargetPath)) { New-Item -Path $TargetPath -Force | Out-Null }
            New-ItemProperty -Path $TargetPath -Name $TargetValueName -Value $num -PropertyType DWord -Force | Out-Null
            Write-Host "[OK] Restored $DisplayLabel = $num." -ForegroundColor Green
        }
    }
}

$userRoot = Get-UserHiveRoot -Sid $UserSid
$gameConfigStore = Join-Path $userRoot 'System\GameConfigStore'
$gameDvrKey = Join-Path $userRoot 'Software\Microsoft\Windows\CurrentVersion\GameDVR'
$InstallDir = Find-ControlInstallDirFallback -Preferred $InstallDir -UserRoot $userRoot

if ($Restore) {
    Write-Host "Restoring Windows Exploit Protection, MPO, TDR, GameDVR & Defender defaults..." -ForegroundColor Cyan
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

    if (Test-Path $backupPath) {
        $hasOverlayBak = Get-ItemProperty $backupPath -Name 'OverlayTestMode' -ErrorAction SilentlyContinue
        if ($null -ne $hasOverlayBak) {
            Restore-OriginalRegDword -BackupName 'OverlayTestMode' -TargetPath $dwmPath -TargetValueName 'OverlayTestMode' -DisplayLabel 'Dwm\OverlayTestMode'
        } elseif (Test-Path $dwmPath) {
            Remove-ItemProperty -Path $dwmPath -Name OverlayTestMode -ErrorAction SilentlyContinue
            Write-Host "[OK] Removed OverlayTestMode (Windows MPO restored to default; reboot to apply)." -ForegroundColor Green
        }
    } elseif (Test-Path $dwmPath) {
        Remove-ItemProperty -Path $dwmPath -Name OverlayTestMode -ErrorAction SilentlyContinue
        Write-Host "[OK] Removed OverlayTestMode (Windows MPO restored to default; reboot to apply)." -ForegroundColor Green
    }

    Restore-OriginalRegDword -BackupName 'TdrDelay' -TargetPath $gfxPath -TargetValueName 'TdrDelay' -DisplayLabel 'GraphicsDrivers\TdrDelay'
    Restore-OriginalRegDword -BackupName 'TdrDdiDelay' -TargetPath $gfxPath -TargetValueName 'TdrDdiDelay' -DisplayLabel 'GraphicsDrivers\TdrDdiDelay'
    Restore-OriginalRegDword -BackupName 'GameDVR_Enabled' -TargetPath $gameConfigStore -TargetValueName 'GameDVR_Enabled' -DisplayLabel 'GameConfigStore\GameDVR_Enabled'
    Restore-OriginalRegDword -BackupName 'AppCaptureEnabled' -TargetPath $gameDvrKey -TargetValueName 'AppCaptureEnabled' -DisplayLabel 'GameDVR\AppCaptureEnabled'

    if (Test-Path $backupPath) {
        $defPath = $null
        try { $defPath = (Get-ItemProperty $backupPath -Name 'DefenderExcludedPath' -ErrorAction Stop).DefenderExcludedPath } catch {}
        if ($defPath -and (Get-Command Remove-MpPreference -ErrorAction SilentlyContinue)) {
            try {
                Remove-MpPreference -ExclusionPath $defPath -ErrorAction Stop
                Write-Host "[OK] Removed Windows Defender exclusion: $defPath" -ForegroundColor Green
            } catch {
                Write-Host "[!] Could not remove Defender exclusion: $($_.Exception.Message)" -ForegroundColor Yellow
            }
        }
        $cfaJson = $null
        try { $cfaJson = (Get-ItemProperty $backupPath -Name 'DefenderAllowedApps' -ErrorAction Stop).DefenderAllowedApps } catch {}
        if ($cfaJson -and (Get-Command Remove-MpPreference -ErrorAction SilentlyContinue)) {
            try {
                foreach ($appExe in ($cfaJson | ConvertFrom-Json)) {
                    Remove-MpPreference -ControlledFolderAccessAllowedApplications $appExe -ErrorAction SilentlyContinue
                }
                Write-Host "[OK] Restored Controlled Folder Access allowed-app defaults." -ForegroundColor Green
            } catch {}
        }
        $pausedJson = $null
        try { $pausedJson = (Get-ItemProperty $backupPath -Name 'PausedAudioServices' -ErrorAction Stop).PausedAudioServices } catch {}
        if ($pausedJson) {
            try {
                foreach ($entry in ($pausedJson | ConvertFrom-Json)) {
                    Set-Service -Name $entry.Name -StartupType $entry.StartType -ErrorAction SilentlyContinue
                    if ($entry.StartType -eq 'Automatic') { Start-Service -Name $entry.Name -ErrorAction SilentlyContinue }
                    Write-Host "[OK] Restored $($entry.Name) startup type to $($entry.StartType)." -ForegroundColor Green
                }
            } catch {}
        }
        $nahStart = $null
        try { $nahStart = (Get-ItemProperty $backupPath -Name 'NahimicServiceStart' -ErrorAction Stop).NahimicServiceStart } catch {}
        if ($nahStart -and (-not $pausedJson)) {
            try {
                Set-Service -Name 'NahimicService' -StartupType $nahStart -ErrorAction Stop
                if ($nahStart -eq 'Automatic') { Start-Service -Name 'NahimicService' -ErrorAction SilentlyContinue }
                Write-Host "[OK] Restored NahimicService startup type to $nahStart." -ForegroundColor Green
            } catch {
                Write-Host "[!] Could not restore NahimicService: $($_.Exception.Message)" -ForegroundColor Yellow
            }
        }
        Remove-Item -Path $backupPath -Recurse -Force -ErrorAction SilentlyContinue
    }
    if (-not $NoPause) { Read-Host "Press Enter to close" }
    exit 0
}

Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "  Control - Windows Long-Session Stability Tweaks (Admin)" -ForegroundColor White
Write-Host "==================================================================" -ForegroundColor Cyan

# 1. Disable CFG strictly for Control executables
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
    Write-Host "[!] Set-ProcessMitigation unavailable; disable CFG manually in Windows Security -> Exploit Protection." -ForegroundColor Yellow
}

# 2. Optional Windows MPO disable (OverlayTestMode = 5)
$applyMpo = $AutoApplyAll
if (-not $AutoApplyAll) {
    Write-Host ""
    Write-Host "[Step 2] Windows Multiplane Overlay (MPO) fix (OverlayTestMode = 5):" -ForegroundColor Yellow
    Write-Host "  Prevents sudden black screens (LiveKernelEvent 1b8) with GPU Overlays or hybrid laptops."
    $ans = Read-Host "  Apply Windows MPO fix (reboot recommended)? [Y/N]"
    $applyMpo = ($ans -match '^[Yy]')
}
if ($applyMpo) {
    if (-not (Test-Path $dwmPath)) { New-Item -Path $dwmPath -Force | Out-Null }
    Save-OriginalRegValue -BackupName 'OverlayTestMode' -SourcePath $dwmPath -SourceValueName 'OverlayTestMode'
    New-ItemProperty -Path $dwmPath -Name OverlayTestMode -Value 5 -PropertyType DWord -Force | Out-Null
    Write-Host "[OK] Set HKLM:\SOFTWARE\Microsoft\Windows\Dwm\OverlayTestMode = 5 (previous value saved for Restore)." -ForegroundColor Green
} else {
    Write-Host "[Skipped] Windows MPO left at default." -ForegroundColor Gray
}

# 3. Optional GPU TDR Timeout Guard (TdrDelay=10, TdrDdiDelay=10)
$applyTdr = $AutoApplyAll
if (-not $AutoApplyAll) {
    Write-Host ""
    Write-Host "[Step 3] Long-Session GPU Timeout Guard (TdrDelay = 10s, TdrDdiDelay = 10s):" -ForegroundColor Yellow
    Write-Host "  Prevents Windows' 2s GPU timeout (0x887A0006 DXGI_ERROR_DEVICE_HUNG / black screen) during"
    Write-Host "  heavy boss scenes (Anchor, Mold-1, Former, Ashtray Maze) or NVIDIA Alt+Z recording."
    $ansTdr = Read-Host "  Apply 10s TDR timeout guard? [Y/N]"
    $applyTdr = ($ansTdr -match '^[Yy]')
}
if ($applyTdr) {
    if (-not (Test-Path $gfxPath)) { New-Item -Path $gfxPath -Force | Out-Null }
    Save-OriginalRegValue -BackupName 'TdrDelay' -SourcePath $gfxPath -SourceValueName 'TdrDelay'
    Save-OriginalRegValue -BackupName 'TdrDdiDelay' -SourcePath $gfxPath -SourceValueName 'TdrDdiDelay'
    $curTdr = (Get-ItemProperty $gfxPath -Name 'TdrDelay' -ErrorAction SilentlyContinue).TdrDelay
    if ($null -eq $curTdr -or [int]$curTdr -lt 10) {
        New-ItemProperty -Path $gfxPath -Name TdrDelay -Value 10 -PropertyType DWord -Force | Out-Null
    }
    $curDdi = (Get-ItemProperty $gfxPath -Name 'TdrDdiDelay' -ErrorAction SilentlyContinue).TdrDdiDelay
    if ($null -eq $curDdi -or [int]$curDdi -lt 10) {
        New-ItemProperty -Path $gfxPath -Name TdrDdiDelay -Value 10 -PropertyType DWord -Force | Out-Null
    }
    Write-Host "[OK] Enabled 10-second GPU TDR Guard (reverts cleanly on Restore; reboot to apply)." -ForegroundColor Green
} else {
    Write-Host "[Skipped] GPU TDR Delay left at Windows default." -ForegroundColor Gray
}

# 4. Optional Xbox Game Bar / GameDVR Capture Disable (prevents CoherentGTCore.dll 0xc0000005 triple-overlay CTDs)
$applyDvr = $AutoApplyAll
if (-not $AutoApplyAll) {
    Write-Host ""
    Write-Host "[Step 4] Disable Xbox Game Bar / GameDVR Background Overlay Hooks:" -ForegroundColor Yellow
    Write-Host "  Stops silent GameDVR swapchain hooks from colliding with NVIDIA/Steam/Discord overlays"
    Write-Host "  and triggering CoherentGTCore.dll (0xc0000005) crashes in multi-hour sessions."
    $ansDvr = Read-Host "  Disable Xbox Game Bar / GameDVR capture hooks? [Y/N]"
    $applyDvr = ($ansDvr -match '^[Yy]')
}
if ($applyDvr) {
    $isDualCcdX3d = $false
    try {
        $cpuInfo = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cpuInfo -and $cpuInfo.Name -match '(7900|7950|9900|9950)X3D') { $isDualCcdX3d = $true }
    } catch {}
    Save-OriginalRegValue -BackupName 'AppCaptureEnabled' -SourcePath $gameDvrKey -SourceValueName 'AppCaptureEnabled'
    if (-not (Test-Path $gameDvrKey)) { New-Item -Path $gameDvrKey -Force | Out-Null }
    New-ItemProperty -Path $gameDvrKey -Name AppCaptureEnabled -Value 0 -PropertyType DWord -Force | Out-Null
    if ($isDualCcdX3d) {
        Write-Host "[OK] AMD Dual-CCD X3D detected: Disabled Background AppCapture ONLY (kept Xbox Game Bar ON for 3D V-Cache core parking)." -ForegroundColor Green
    } else {
        Save-OriginalRegValue -BackupName 'GameDVR_Enabled' -SourcePath $gameConfigStore -SourceValueName 'GameDVR_Enabled'
        if (-not (Test-Path $gameConfigStore)) { New-Item -Path $gameConfigStore -Force | Out-Null }
        New-ItemProperty -Path $gameConfigStore -Name GameDVR_Enabled -Value 0 -PropertyType DWord -Force | Out-Null
        Write-Host "[OK] Disabled GameDVR / AppCapture background hooks (reverts cleanly on Restore)." -ForegroundColor Green
    }
} else {
    Write-Host "[Skipped] Xbox Game Bar / GameDVR left unchanged." -ForegroundColor Gray
}

# 5. Optional Windows Defender Exclusion + Controlled Folder Access Save-Guard
if ($InstallDir -and (Get-Command Add-MpPreference -ErrorAction SilentlyContinue)) {
    $applyDef = $AutoApplyAll
    if (-not $AutoApplyAll) {
        Write-Host ""
        Write-Host "[Step 5] Windows Defender Streaming & Controlled Folder Access Guard:" -ForegroundColor Yellow
        Write-Host "  Excludes ONLY '$InstallDir' so real-time scans do not stall 40+ GB .rmdp sectors,"
        Write-Host "  and allows Control EXEs through Controlled Folder Access (prevents blocked saves)."
        $ansDef = Read-Host "  Apply Windows Defender folder & save protection guard? [Y/N]"
        $applyDef = ($ansDef -match '^[Yy]')
    }
    if ($applyDef) {
        try {
            $normDir = $InstallDir.TrimEnd('\')
            $already = $false
            $mp = $null
            try {
                $mp = Get-MpPreference -ErrorAction Stop
                if ($mp.ExclusionPath) {
                    $already = @($mp.ExclusionPath | Where-Object { $_.TrimEnd('\') -ieq $normDir }).Count -gt 0
                }
            } catch {}
            if (-not $already) {
                Add-MpPreference -ExclusionPath $normDir -ErrorAction Stop
                if (-not (Test-Path $backupPath)) { New-Item -Path $backupPath -Force | Out-Null }
                $hasDef = Get-ItemProperty $backupPath -Name 'DefenderExcludedPath' -ErrorAction SilentlyContinue
                if ($null -eq $hasDef) {
                    New-ItemProperty -Path $backupPath -Name DefenderExcludedPath -Value $normDir -PropertyType String -Force | Out-Null
                }
            }
            Write-Host "[OK] Windows Defender exclusion active for Control folder." -ForegroundColor Green

            if ($mp -and ($mp.EnableControlledFolderAccess -in @(1, 2))) {
                $addedApps = @()
                foreach ($exeName in @('Control_DX12.exe', 'Control_DX11.exe', 'Control.exe')) {
                    $exeFull = Join-Path $normDir $exeName
                    if ((Test-Path $exeFull) -and (-not ($mp.ControlledFolderAccessAllowedApplications -contains $exeFull))) {
                        Add-MpPreference -ControlledFolderAccessAllowedApplications $exeFull -ErrorAction SilentlyContinue
                        $addedApps += $exeFull
                    }
                }
                if ($addedApps.Count -gt 0) {
                    if (-not (Test-Path $backupPath)) { New-Item -Path $backupPath -Force | Out-Null }
                    New-ItemProperty -Path $backupPath -Name DefenderAllowedApps -Value ($addedApps | ConvertTo-Json -Compress) -PropertyType String -Force | Out-Null
                    Write-Host "[OK] Whitelisted Control executables under Controlled Folder Access." -ForegroundColor Green
                }
            }
        } catch {
            Write-Host "[!] Windows Defender is managed by a third-party Antivirus or policy ($($_.Exception.Message))." -ForegroundColor Yellow
            Write-Host "    If using Bitdefender / Kaspersky / Norton / Avast / Malwarebytes, manually exclude '$InstallDir'." -ForegroundColor Gray
        }
    } else {
        Write-Host "[Skipped] Windows Defender exclusions left unchanged." -ForegroundColor Gray
    }
}

# 6. Optional Brand-Agnostic Audio Injector Service Check (OEM Nahimic, ASUS Sonic Studio, A-Volute)
$injectorRules = @(
    @{ Pattern='^(NahimicService|Nahimic.*)$'; Vendor='Nahimic / A-Volute Audio Injector (MSI/ASRock/OEM)' },
    @{ Pattern='^(SS3Svc|SSUService|AsusAudioService).*$'; Vendor='ASUS Sonic Studio / Audio Injector' }
)
$runningAudioSvcs = @()
foreach ($svc in (Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Running' })) {
    foreach ($r in $injectorRules) {
        if ($svc.Name -match $r.Pattern) {
            if (@($runningAudioSvcs | Where-Object { $_.Name -eq $svc.Name }).Count -eq 0) {
                $runningAudioSvcs += [PSCustomObject]@{ Name=$svc.Name; StartType=[string]$svc.StartType; Vendor=$r.Vendor }
            }
            break
        }
    }
}

if ($runningAudioSvcs.Count -gt 0 -and (-not $AutoApplyAll)) {
    Write-Host ""
    Write-Host "[Step 6] Third-Party Audio Injector Service(s) Detected:" -ForegroundColor Yellow
    foreach ($rs in $runningAudioSvcs) { Write-Host "  - $($rs.Name) ($($rs.Vendor))" -ForegroundColor White }
    Write-Host "  OEM audio injectors hook DX12 processes and can trigger delayed crashes in long sessions."
    Write-Host "  Standard Windows/Realtek speakers continue working normally when paused."
    $ansAud = Read-Host "  Temporarily stop & set these service(s) to Manual (reversible on Restore)? [Y/N]"
    if ($ansAud -match '^[Yy]') {
        try {
            if (-not (Test-Path $backupPath)) { New-Item -Path $backupPath -Force | Out-Null }
            $savedList = @()
            $hasPaused = Get-ItemProperty $backupPath -Name 'PausedAudioServices' -ErrorAction SilentlyContinue
            if ($hasPaused) { $savedList = @($hasPaused.PausedAudioServices | ConvertFrom-Json) }
            foreach ($rs in $runningAudioSvcs) {
                if (@($savedList | Where-Object { $_.Name -eq $rs.Name }).Count -eq 0) {
                    $savedList += [PSCustomObject]@{ Name=$rs.Name; StartType=$rs.StartType }
                }
                Stop-Service -Name $rs.Name -Force -ErrorAction SilentlyContinue
                Set-Service -Name $rs.Name -StartupType Manual -ErrorAction SilentlyContinue
                Write-Host "[OK] Paused $($rs.Name) & set to Manual (restores cleanly on Restore)." -ForegroundColor Green
            }
            New-ItemProperty -Path $backupPath -Name PausedAudioServices -Value ($savedList | ConvertTo-Json -Compress) -PropertyType String -Force | Out-Null
        } catch {
            Write-Host "[!] Could not modify audio injector service(s): $($_.Exception.Message)" -ForegroundColor Yellow
        }
    } else {
        Write-Host "[Skipped] Audio injector service(s) left running." -ForegroundColor Gray
    }
}

Write-Host ""
Write-Host "Done! Reboot once for MPO / TDR changes, and revert anytime via '2-Restore Original Settings.bat'." -ForegroundColor Cyan
if (-not $NoPause) { Read-Host "Press Enter to close" }
