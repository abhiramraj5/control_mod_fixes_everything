<#
.SYNOPSIS
    Applies, inspects, or fully reverses Windows-level stability tweaks for Control & Control Ultimate Edition.
.DESCRIPTION
    Author: razzprime23 (MIT License)
    Every single setting saves its exact previous state under HKLM:\SOFTWARE\ControlFixToolkit\Backup
    so you can inspect live values (-Status), restore OEM audio services only (-RestoreAudio,
    fixing Nahimic / ASUS Sonic Studio immediately), or revert ALL Windows tweaks cleanly (-Restore)
    even after Control has been uninstalled.
    1. Per-executable Control Flow Guard (CFG) OFF ONLY for Control_DX12.exe & Control_DX11.exe.
    2. Optional Windows Multiplane Overlay (MPO) fix (OverlayTestMode = 5).
    3. Optional GPU TDR Timeout Guard (TdrDelay = 10, TdrDdiDelay = 10).
    4. Optional Xbox Game Bar / GameDVR background capture disable (keeps Game Bar ON for dual-CCD AMD X3D).
    5. Optional Windows Defender folder exclusion + Controlled Folder Access EXE whitelist.
    6. Optional OEM Audio Injector pause (Nahimic / ASUS Sonic Studio) — default N, warns clearly that
       pausing NahimicService disables Nahimic EQ/surround across ALL apps until restored!
#>
[CmdletBinding()]
param(
    [string]$InstallDir = '',
    [string]$UserSid = '',
    [switch]$Restore,
    [switch]$RestoreAudio,
    [switch]$Status,
    [switch]$AutoApplyAll,
    [switch]$NoPause
)

$ErrorActionPreference = 'Stop'
if (-not $UserSid) {
    try { $UserSid = ([Security.Principal.WindowsIdentity]::GetCurrent()).User.Value } catch {}
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ((-not $Status) -and (-not $isAdmin)) {
    Write-Host "[!] Administrator privileges are required to modify or restore Windows CFG / DWM / TDR / Defender / Services." -ForegroundColor Yellow
    $argList = "-NoProfile -ExecutionPolicy Bypass -File `"$($MyInvocation.MyCommand.Path)`""
    if ($InstallDir) { $argList += " -InstallDir `"$InstallDir`"" }
    if ($UserSid) { $argList += " -UserSid `"$UserSid`"" }
    if ($Restore) { $argList += " -Restore" }
    if ($RestoreAudio) { $argList += " -RestoreAudio" }
    if ($AutoApplyAll) { $argList += " -AutoApplyAll" }
    if ($NoPause) { $argList += " -NoPause" }
    Start-Process powershell -Verb RunAs -ArgumentList $argList
    exit 0
}

$dwmPath = 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm'
$gfxPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'
$backupPath = 'HKLM:\SOFTWARE\ControlFixToolkit\Backup'
$hasProcMitigation = ($null -ne (Get-Command Set-ProcessMitigation -ErrorAction SilentlyContinue))
$injectorPattern = '^(NahimicService|Nahimic.*|SS3Svc.*|SSUService|AsusAudioService.*|AVolute.*)$'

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

function Get-BackupValue {
    param([string]$Name)
    if (-not (Test-Path $backupPath)) { return $null }
    try { return (Get-ItemProperty $backupPath -Name $Name -ErrorAction Stop).$Name } catch { return $null }
}

function Remove-BackupKeyIfEmpty {
    if (-not (Test-Path $backupPath)) { return }
    try {
        $props = (Get-Item -Path $backupPath -ErrorAction Stop).Property
        if (-not $props -or $props.Count -eq 0) {
            Remove-Item -Path $backupPath -Recurse -Force -ErrorAction SilentlyContinue
        }
    } catch {}
}

function Restore-OriginalRegDword {
    param([string]$BackupName, [string]$TargetPath, [string]$TargetValueName, [string]$DisplayLabel)
    $b = Get-BackupValue -Name $BackupName
    if ($null -eq $b) { return }
    if ($b -eq '__ABSENT__') {
        Remove-ItemProperty -Path $TargetPath -Name $TargetValueName -ErrorAction SilentlyContinue
        Write-Host "[OK] Removed $DisplayLabel (restored original absent default)." -ForegroundColor Green
    } else {
        [int]$num = 0
        if ([int]::TryParse($b, [ref]$num)) {
            if (-not (Test-Path $TargetPath)) { New-Item -Path $TargetPath -Force | Out-Null }
            New-ItemProperty -Path $TargetPath -Name $TargetValueName -Value $num -PropertyType DWord -Force | Out-Null
            Write-Host "[OK] Restored $DisplayLabel = $num (exact original value preserved)." -ForegroundColor Green
        }
    }
}

function Show-TweaksStatus {
    param([string]$GameConfigStore, [string]$GameDvrKey)
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host "  Control Fix Pack - Windows Tweaks Live Status vs Original Backup" -ForegroundColor White
    Write-Host "==================================================================" -ForegroundColor Cyan

    foreach ($exe in @('Control_DX12.exe', 'Control_DX11.exe')) {
        $cfgVal = 'Unknown'
        try {
            $m = Get-ProcessMitigation -Name $exe -ErrorAction Stop
            $cfgVal = [string]$m.Cfg.Enable
        } catch {}
        Write-Host ("  CFG ({0,-16}) : {1}" -f $exe, $cfgVal)
    }

    $mpo = (Get-ItemProperty $dwmPath -Name 'OverlayTestMode' -ErrorAction SilentlyContinue).OverlayTestMode
    $mpoBak = Get-BackupValue -Name 'OverlayTestMode'
    Write-Host ("  MPO OverlayTestMode    : {0}  (Saved original: {1})" -f $(if ($null -eq $mpo) { '<absent/default>' } else { $mpo }), $(if ($null -eq $mpoBak) { '<none>' } else { $mpoBak }))

    $tdr = (Get-ItemProperty $gfxPath -Name 'TdrDelay' -ErrorAction SilentlyContinue).TdrDelay
    $tdrBak = Get-BackupValue -Name 'TdrDelay'
    Write-Host ("  GPU TdrDelay           : {0}  (Saved original: {1})" -f $(if ($null -eq $tdr) { '<absent/2s>' } else { "${tdr}s" }), $(if ($null -eq $tdrBak) { '<none>' } else { $tdrBak }))

    $ddi = (Get-ItemProperty $gfxPath -Name 'TdrDdiDelay' -ErrorAction SilentlyContinue).TdrDdiDelay
    $ddiBak = Get-BackupValue -Name 'TdrDdiDelay'
    Write-Host ("  GPU TdrDdiDelay        : {0}  (Saved original: {1})" -f $(if ($null -eq $ddi) { '<absent/5s>' } else { "${ddi}s" }), $(if ($null -eq $ddiBak) { '<none>' } else { $ddiBak }))

    $dvr = (Get-ItemProperty $GameConfigStore -Name 'GameDVR_Enabled' -ErrorAction SilentlyContinue).GameDVR_Enabled
    $dvrBak = Get-BackupValue -Name 'GameDVR_Enabled'
    Write-Host ("  GameDVR_Enabled        : {0}  (Saved original: {1})" -f $(if ($null -eq $dvr) { '<absent>' } else { $dvr }), $(if ($null -eq $dvrBak) { '<none>' } else { $dvrBak }))

    $cap = (Get-ItemProperty $GameDvrKey -Name 'AppCaptureEnabled' -ErrorAction SilentlyContinue).AppCaptureEnabled
    $capBak = Get-BackupValue -Name 'AppCaptureEnabled'
    Write-Host ("  AppCaptureEnabled      : {0}  (Saved original: {1})" -f $(if ($null -eq $cap) { '<absent>' } else { $cap }), $(if ($null -eq $capBak) { '<none>' } else { $capBak }))

    $defBak = Get-BackupValue -Name 'DefenderExcludedPath'
    Write-Host ("  Defender Exclusion Bak : {0}" -f $(if ($null -eq $defBak) { '<none>' } else { $defBak }))
    $cfaBak = Get-BackupValue -Name 'DefenderAllowedApps'
    Write-Host ("  CFA Allowed Apps Bak   : {0}" -f $(if ($null -eq $cfaBak) { '<none>' } else { $cfaBak }))

    $audBak = Get-BackupValue -Name 'PausedAudioServices'
    $nahBak = Get-BackupValue -Name 'NahimicServiceStart'
    Write-Host ("  Paused Audio Backup    : {0}" -f $(if ($audBak) { $audBak } elseif ($nahBak) { "NahimicService ($nahBak)" } else { '<none>' }))

    $svcs = @(Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match $injectorPattern })
    if ($svcs.Count -gt 0) {
        Write-Host ""
        Write-Host "  Detected OEM Audio Services:" -ForegroundColor Yellow
        foreach ($s in $svcs) {
            $col = if ($s.Status -eq 'Running') { 'Green' } else { 'Yellow' }
            Write-Host ("    - {0,-22} Status={1,-8} StartType={2}" -f $s.Name, $s.Status, $s.StartType) -ForegroundColor $col
        }
    }
    Write-Host ""
}

function Restore-AudioServices {
    $restoredAny = $false
    $entries = @()
    $pausedJson = Get-BackupValue -Name 'PausedAudioServices'
    if ($pausedJson) {
        try {
            $parsed = $pausedJson | ConvertFrom-Json
            $entries = @($parsed)
        } catch {}
    }
    $nahStart = Get-BackupValue -Name 'NahimicServiceStart'
    if ($entries.Count -eq 0 -and $nahStart) {
        $entries = @([PSCustomObject]@{ Name = 'NahimicService'; StartType = $nahStart })
    }
    # Fallback: if no backup key exists (or was lost), still restore stopped/Manual NahimicService if present
    if ($entries.Count -eq 0) {
        $nahSvc = Get-Service -Name 'NahimicService' -ErrorAction SilentlyContinue
        if ($nahSvc -and ($nahSvc.StartType -eq 'Manual' -or $nahSvc.StartType -eq 'Disabled' -or $nahSvc.Status -ne 'Running')) {
            $entries = @([PSCustomObject]@{ Name = 'NahimicService'; StartType = 'Automatic' })
        }
    }

    foreach ($entry in $entries) {
        $svcName = [string]$entry.Name
        $origStart = [string]$entry.StartType
        if (-not $svcName) { continue }
        if (-not $origStart) { $origStart = 'Automatic' }
        $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
        if (-not $svc) {
            Write-Host "[i] Service $svcName is not installed on this PC." -ForegroundColor Gray
            continue
        }
        try {
            Set-Service -Name $svcName -StartupType $origStart -ErrorAction Stop
            if ($origStart -eq 'Automatic') {
                Start-Service -Name $svcName -ErrorAction Stop
            }
            $check = Get-Service -Name $svcName -ErrorAction SilentlyContinue
            $col = if ($check -and $check.Status -eq 'Running') { 'Green' } else { 'Yellow' }
            Write-Host "[OK] Restored $svcName -> StartType=$($check.StartType), Status=$($check.Status)." -ForegroundColor $col
            $restoredAny = $true
        } catch {
            Write-Host "[!] Could not fully restore ${svcName}: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    if (Test-Path $backupPath) {
        Remove-ItemProperty -Path $backupPath -Name 'PausedAudioServices' -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path $backupPath -Name 'NahimicServiceStart' -ErrorAction SilentlyContinue
        Remove-BackupKeyIfEmpty
    }
    if (-not $restoredAny) {
        Write-Host "[OK] No paused OEM audio injector services needed restoring." -ForegroundColor Green
    } else {
        Write-Host "[i] If the Nahimic app was already open, close and reopen Nahimic to refresh EQ/audio controls." -ForegroundColor Cyan
    }
}

function Invoke-FullRestore {
    param([string]$GameConfigStore, [string]$GameDvrKey)
    Write-Host "Restoring ALL Windows tweaks (CFG, MPO, TDR, GameDVR, Defender/CFA & Audio Services)..." -ForegroundColor Cyan
    if ($hasProcMitigation) {
        foreach ($exe in @('Control_DX12.exe', 'Control_DX11.exe')) {
            try {
                Set-ProcessMitigation -Name $exe -Reset -ErrorAction SilentlyContinue
                Write-Host "[OK] Reset Exploit Protection (CFG) for $exe." -ForegroundColor Green
            } catch {
                Write-Host "[!] Could not reset Exploit Protection for ${exe}: $($_.Exception.Message)" -ForegroundColor Yellow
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
    Restore-OriginalRegDword -BackupName 'GameDVR_Enabled' -TargetPath $GameConfigStore -TargetValueName 'GameDVR_Enabled' -DisplayLabel 'GameConfigStore\GameDVR_Enabled'
    Restore-OriginalRegDword -BackupName 'AppCaptureEnabled' -TargetPath $GameDvrKey -TargetValueName 'AppCaptureEnabled' -DisplayLabel 'GameDVR\AppCaptureEnabled'

    if (Test-Path $backupPath) {
        $defPath = Get-BackupValue -Name 'DefenderExcludedPath'
        if ($defPath -and (Get-Command Remove-MpPreference -ErrorAction SilentlyContinue)) {
            try {
                Remove-MpPreference -ExclusionPath $defPath -ErrorAction Stop
                Write-Host "[OK] Removed Windows Defender exclusion: $defPath" -ForegroundColor Green
            } catch {
                Write-Host "[!] Could not remove Defender exclusion: $($_.Exception.Message)" -ForegroundColor Yellow
            }
        }
        $cfaJson = Get-BackupValue -Name 'DefenderAllowedApps'
        if ($cfaJson -and (Get-Command Remove-MpPreference -ErrorAction SilentlyContinue)) {
            try {
                foreach ($appExe in ($cfaJson | ConvertFrom-Json)) {
                    Remove-MpPreference -ControlledFolderAccessAllowedApplications $appExe -ErrorAction SilentlyContinue
                }
                Write-Host "[OK] Restored Controlled Folder Access allowed-app defaults." -ForegroundColor Green
            } catch {}
        }
    }

    Restore-AudioServices

    if (Test-Path $backupPath) {
        Remove-Item -Path $backupPath -Recurse -Force -ErrorAction SilentlyContinue
    }
    Write-Host ""
    Write-Host "[OK] Full Windows tweak restore completed. Reboot once for MPO / TDR changes to take full effect." -ForegroundColor Green
}

$userRoot = Get-UserHiveRoot -Sid $UserSid
$gameConfigStore = Join-Path $userRoot 'System\GameConfigStore'
$gameDvrKey = Join-Path $userRoot 'Software\Microsoft\Windows\CurrentVersion\GameDVR'
$InstallDir = Find-ControlInstallDirFallback -Preferred $InstallDir -UserRoot $userRoot

if ($Status) {
    Show-TweaksStatus -GameConfigStore $gameConfigStore -GameDvrKey $gameDvrKey
    if (-not $NoPause) { Read-Host "Press Enter to close" }
    exit 0
}

if ($RestoreAudio) {
    Restore-AudioServices
    if (-not $NoPause) { Read-Host "Press Enter to close" }
    exit 0
}

if ($Restore) {
    Invoke-FullRestore -GameConfigStore $gameConfigStore -GameDvrKey $gameDvrKey
    if (-not $NoPause) { Read-Host "Press Enter to close" }
    exit 0
}

if (-not $AutoApplyAll) {
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host "  Control - Reversible Windows Stability Tweaks (Admin)" -ForegroundColor White
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host "  Every tweak saves its exact previous value before changing it." -ForegroundColor Gray
    Write-Host ""
    Write-Host "  [1] Apply Windows Stability Tweaks (Interactive [Y/N] per item)" -ForegroundColor White
    Write-Host "  [2] View Current Status vs Saved Original Backups (Read-Only)" -ForegroundColor White
    Write-Host "  [3] Restore Audio Services ONLY (Fix Nahimic / ASUS Sonic Studio)" -ForegroundColor Green
    Write-Host "  [4] Restore ALL Windows Tweaks to Original Defaults" -ForegroundColor Yellow
    Write-Host "  [0] Exit" -ForegroundColor Gray
    $menuPick = Read-Host "`nSelect an option [1-4, 0]"
    switch ($menuPick) {
        '2' {
            Show-TweaksStatus -GameConfigStore $gameConfigStore -GameDvrKey $gameDvrKey
            if (-not $NoPause) { Read-Host "Press Enter to close" }
            exit 0
        }
        '3' {
            Restore-AudioServices
            if (-not $NoPause) { Read-Host "Press Enter to close" }
            exit 0
        }
        '4' {
            Invoke-FullRestore -GameConfigStore $gameConfigStore -GameDvrKey $gameDvrKey
            if (-not $NoPause) { Read-Host "Press Enter to close" }
            exit 0
        }
        '0' { exit 0 }
        '1' { }
        default { exit 0 }
    }
}

Write-Host ""
Write-Host "Applying selected Windows tweaks (reversible anytime via Option [3]/[4] or Script #2)..." -ForegroundColor Cyan

# 1. Disable CFG strictly for Control executables
$applyCfg = $AutoApplyAll
if (-not $AutoApplyAll) {
    Write-Host ""
    Write-Host "[Step 1] Control Flow Guard (CFG) OFF for Control EXEs ONLY:" -ForegroundColor Yellow
    Write-Host "  Fixes DX12 micro-stutters without weakening Windows system-wide CFG."
    $ansCfg = Read-Host "  Apply per-EXE CFG Off? [Y/N] (Enter = Y)"
    $applyCfg = ([string]::IsNullOrWhiteSpace($ansCfg) -or $ansCfg -match '^[Yy]')
}
if ($applyCfg -and $hasProcMitigation) {
    foreach ($exe in @('Control_DX12.exe', 'Control_DX11.exe')) {
        try {
            Set-ProcessMitigation -Name $exe -Disable CFG
            Write-Host "[OK] Disabled Control Flow Guard (CFG) for $exe." -ForegroundColor Green
        } catch {
            Write-Host "[!] Could not update CFG for ${exe}: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }
} elseif (-not $applyCfg) {
    Write-Host "[Skipped] CFG left unchanged." -ForegroundColor Gray
} else {
    Write-Host "[!] Set-ProcessMitigation unavailable; disable CFG manually in Windows Security -> Exploit Protection." -ForegroundColor Yellow
}

# 2. Optional Windows MPO disable (OverlayTestMode = 5)
$applyMpo = $AutoApplyAll
if (-not $AutoApplyAll) {
    Write-Host ""
    Write-Host "[Step 2] Windows Multiplane Overlay (MPO) fix (OverlayTestMode = 5):" -ForegroundColor Yellow
    Write-Host "  Prevents sudden black screens (LiveKernelEvent 1b8) with GPU Overlays or hybrid laptops."
    $ans = Read-Host "  Apply Windows MPO fix (reboot recommended)? [Y/N] (Enter = N)"
    $applyMpo = ($ans -match '^[Yy]')
}
if ($applyMpo) {
    if (-not (Test-Path $dwmPath)) { New-Item -Path $dwmPath -Force | Out-Null }
    Save-OriginalRegValue -BackupName 'OverlayTestMode' -SourcePath $dwmPath -SourceValueName 'OverlayTestMode'
    New-ItemProperty -Path $dwmPath -Name OverlayTestMode -Value 5 -PropertyType DWord -Force | Out-Null
    Write-Host "[OK] Set HKLM:\SOFTWARE\Microsoft\Windows\Dwm\OverlayTestMode = 5 (original saved for Restore)." -ForegroundColor Green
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
    $ansTdr = Read-Host "  Apply 10s TDR timeout guard? [Y/N] (Enter = N)"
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
    $ansDvr = Read-Host "  Disable Xbox Game Bar / GameDVR capture hooks? [Y/N] (Enter = N)"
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
        $ansDef = Read-Host "  Apply Windows Defender folder & save protection guard? [Y/N] (Enter = N)"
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

# 6. Optional Brand-Agnostic Audio Injector Service Check (Default N — preserves Nahimic EQ/surround!)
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
    Write-Host "  WARNING: Pausing NahimicService / Sonic Studio disables its EQ, surround & mic FX" -ForegroundColor Yellow
    Write-Host "           system-wide in ALL apps until you run Restore (Option [3]/[4] or Script #2)!" -ForegroundColor Yellow
    Write-Host "  Leave it running [N] unless you actually hit DX12 audio-injector crashes." -ForegroundColor Gray
    $ansAud = Read-Host "  Pause these service(s) temporarily (reversible)? [Y/N] (Enter = N)"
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
                Write-Host "[OK] Paused $($rs.Name) & set to Manual (re-enable anytime via Script #3 Option [3])." -ForegroundColor Green
            }
            New-ItemProperty -Path $backupPath -Name PausedAudioServices -Value ($savedList | ConvertTo-Json -Compress) -PropertyType String -Force | Out-Null
        } catch {
            Write-Host "[!] Could not modify audio injector service(s): $($_.Exception.Message)" -ForegroundColor Yellow
        }
    } else {
        Write-Host "[Skipped] Audio injector service(s) left running (Nahimic/EQ stays active)." -ForegroundColor Green
    }
}

Write-Host ""
Write-Host "Done! Reboot once for MPO / TDR changes. Inspect or undo anytime via:" -ForegroundColor Cyan
Write-Host "  - '3-Apply Windows Stability Tweaks (Admin).bat' -> [2] Status, [3] Restore Audio, [4] Restore ALL" -ForegroundColor White
Write-Host "  - '2-Restore Original Settings.bat' (reverts game files + ALL Windows tweaks)" -ForegroundColor White
if (-not $NoPause) { Read-Host "Press Enter to close" }
