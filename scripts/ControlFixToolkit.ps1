<#
.SYNOPSIS
    Universal Hardware-Aware Fix & Optimizer Toolkit for Control & Control Ultimate Edition.
.DESCRIPTION
    Author: razzprime23
    Safely diagnoses hardware (true 64-bit VRAM, DPI-safe physical display resolution & Hz,
    hybrid CPU P-cores, HDR display state, Optimus laptop GPUs, driver status), backs up
    renderer.ini, and applies balanced presets that eliminate black screens, blurry textures,
    TAA/film-grain ghosting, and frame-pacing stutters while keeping Steam Achievements and
    GPU Overlays (NVIDIA Alt+Z / AMD / Steam) safe.
#>
[CmdletBinding()]
param(
    [ValidateSet('Menu', 'Auto', 'Restore', 'Preset', 'Launchers', 'Walkman')]
    [string]$Mode = 'Menu',
    [ValidateSet('Auto', 'SmoothPerf_DX12', 'SmoothPerf_DX11', 'MinSpec4GB_DX11', 'Balanced6GB_DX12', 'VanillaSafe6GB_DX11', 'High8GB_DX12', 'HighRT8GB_DX12', 'NativeDLAA_DX12')]
    [string]$Preset = 'Auto',
    [ValidateSet('Prompt', 'On', 'Off', 'Skip')]
    [string]$WalkmanMode = 'Prompt',
    [string]$GamePath = '',
    [switch]$CreateDesktopShortcuts,
    [switch]$NoPause
)

$ErrorActionPreference = 'Stop'
$ScriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$PackageRoot = Split-Path -Parent $ScriptRoot
$PackageFolderName = Split-Path -Leaf $PackageRoot
$BackupRoot = Join-Path $PackageRoot 'backups'
$LaunchersDir = Join-Path $PackageRoot 'launchers'
$ReportPath = Join-Path $PackageRoot 'DIAGNOSTIC_REPORT.txt'

# --- Hybrid CPU P-Core Topology & DPI-Safe Display Detector (Win32 API) ---
$NativeHelpersSource = @'
using System;
using System.Runtime.InteropServices;
using System.Collections.Generic;

public class ControlFixCpuTopo {
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool GetLogicalProcessorInformationEx(int RelationshipType, IntPtr Buffer, ref uint ReturnedLength);
    public static string GetInfo() {
        uint len = 0;
        GetLogicalProcessorInformationEx(0, IntPtr.Zero, ref len);
        if (len == 0) return "UNKNOWN|0";
        IntPtr buf = Marshal.AllocHGlobal((int)len);
        try {
            if (!GetLogicalProcessorInformationEx(0, buf, ref len)) return "UNKNOWN|0";
            int offset = 0;
            var cores = new List<Tuple<byte, ulong>>();
            byte maxEff = 0; byte minEff = 255;
            while (offset < len) {
                int rel = Marshal.ReadInt32(buf, offset);
                int size = Marshal.ReadInt32(buf, offset + 4);
                if (size <= 0) break;
                if (rel == 0 && offset + 40 <= len) {
                    byte eff = Marshal.ReadByte(buf, offset + 9);
                    ushort grpCount = (ushort)Marshal.ReadInt16(buf, offset + 30);
                    if (grpCount >= 1) {
                        ulong mask = unchecked((ulong)Marshal.ReadIntPtr(buf, offset + 32).ToInt64());
                        cores.Add(Tuple.Create(eff, mask));
                        if (eff > maxEff) maxEff = eff;
                        if (eff < minEff) minEff = eff;
                    }
                }
                offset += size;
            }
            if (cores.Count == 0 || maxEff == minEff) return "STANDARD|0";
            ulong pMask = 0;
            int pCount = 0;
            foreach (var c in cores) {
                if (c.Item1 == maxEff) { pMask |= c.Item2; pCount++; }
            }
            return "HYBRID|" + pMask.ToString() + "|" + pCount + "|" + cores.Count;
        } finally {
            Marshal.FreeHGlobal(buf);
        }
    }
}

public class ControlFixDisplayInfo {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DEVMODEW {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string dmDeviceName;
        public short dmSpecVersion;
        public short dmDriverVersion;
        public short dmSize;
        public short dmDriverExtra;
        public int dmFields;
        public int dmPositionX;
        public int dmPositionY;
        public int dmDisplayOrientation;
        public int dmDisplayFixedOutput;
        public short dmColor;
        public short dmDuplex;
        public short dmYResolution;
        public short dmTTOption;
        public short dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string dmFormName;
        public short dmLogPixels;
        public int dmBitsPerPel;
        public int dmPelsWidth;
        public int dmPelsHeight;
        public int dmDisplayFlags;
        public int dmDisplayFrequency;
        public int dmICMMethod;
        public int dmICMIntent;
        public int dmMediaType;
        public int dmDitherType;
        public int dmReserved1;
        public int dmReserved2;
        public int dmPanningWidth;
        public int dmPanningHeight;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern bool EnumDisplaySettingsW(string lpszDeviceName, int iModeNum, ref DEVMODEW lpDevMode);

    public static string GetPrimaryMode(string deviceName) {
        DEVMODEW dm = new DEVMODEW();
        dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODEW));
        if (EnumDisplaySettingsW(string.IsNullOrEmpty(deviceName) ? null : deviceName, -1, ref dm)) {
            return dm.dmPelsWidth + "|" + dm.dmPelsHeight + "|" + dm.dmDisplayFrequency;
        }
        return "";
    }

    public static string GetSupportedHz(string deviceName, int width, int height) {
        var set = new SortedSet<int>();
        DEVMODEW dm = new DEVMODEW();
        dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODEW));
        string dev = string.IsNullOrEmpty(deviceName) ? null : deviceName;
        for (int i = 0; EnumDisplaySettingsW(dev, i, ref dm); i++) {
            if (dm.dmPelsWidth == width && dm.dmPelsHeight == height && dm.dmDisplayFrequency >= 30 && dm.dmDisplayFrequency <= 500) {
                set.Add(dm.dmDisplayFrequency);
            }
        }
        return string.Join(",", set);
    }
}
'@

function Write-Banner {
    param([string]$Title)
    Write-Host ""
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host "  $Title" -ForegroundColor White
    Write-Host "==================================================================" -ForegroundColor Cyan
}

function Get-PrimaryScreenInfo {
    try {
        Add-Type -TypeDefinition $NativeHelpersSource -ErrorAction SilentlyContinue | Out-Null
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
        $devName = $null
        try { $devName = [System.Windows.Forms.Screen]::PrimaryScreen.DeviceName } catch {}
        $mode = [ControlFixDisplayInfo]::GetPrimaryMode($devName)
        if ($mode -and $mode -match '^(\d+)\|(\d+)\|(\d+)$') {
            $w = [int]$Matches[1]; $h = [int]$Matches[2]; $hz = [int]$Matches[3]
            if ($w -gt 0 -and $h -gt 0) {
                $hzList = @()
                try {
                    $hzRaw = [ControlFixDisplayInfo]::GetSupportedHz($devName, $w, $h)
                    if ($hzRaw) { $hzList = @($hzRaw.Split(',') | ForEach-Object { [int]$_ }) }
                } catch {}
                if ($hzList.Count -eq 0) { $hzList = @(if ($hz -gt 0) { $hz } else { 60 }) }
                return [PSCustomObject]@{
                    Width       = $w
                    Height      = $h
                    Hz          = if ($hz -gt 0) { $hz } else { 60 }
                    SupportedHz = $hzList
                }
            }
        }
    } catch {}

    try {
        $vc = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { $_.CurrentHorizontalResolution -gt 0 } | Select-Object -First 1
        if ($vc) {
            $hzVal = if ($vc.CurrentRefreshRate) { [int]$vc.CurrentRefreshRate } else { 60 }
            return [PSCustomObject]@{
                Width       = [int]$vc.CurrentHorizontalResolution
                Height      = [int]$vc.CurrentVerticalResolution
                Hz          = $hzVal
                SupportedHz = @($hzVal)
            }
        }
    } catch {}

    return [PSCustomObject]@{ Width = 1920; Height = 1080; Hz = 60; SupportedHz = @(60) }
}

function Get-RefreshSyncAdvice {
    param([int]$CurrentHz, [int[]]$SupportedHz)
    $rates = if ($SupportedHz -and $SupportedHz.Count -gt 0) { @($SupportedHz | Sort-Object -Unique) } else { @($CurrentHz) }
    $has60  = ($rates -contains 60)
    $has120 = ($rates -contains 120)
    $has240 = ($rates -contains 240)
    $ratio  = if ($CurrentHz -gt 0) { [Math]::Round($CurrentHz / 60.0, 2) } else { 1.0 }
    $isExact60Multiple = ($CurrentHz -ge 60 -and ($CurrentHz % 60 -eq 0))
    $halfHz = if ($CurrentHz -ge 96 -and ($CurrentHz % 2 -eq 0)) { [int]($CurrentHz / 2) } else { 0 }

    if ($isExact60Multiple) {
        $div = [int]($CurrentHz / 60)
        return [PSCustomObject]@{
            IsExact60Sync  = $true
            BestTargetFps  = 60
            BestRefreshHz  = $CurrentHz
            Summary        = "PERFECT SYNC: Your panel at ${CurrentHz}Hz divides evenly by 60 FPS (${div}:1). Use in-game VSync OFF + GPU driver V-Sync ON + ONE 60.00 FPS cap."
        }
    }

    $opt = @()
    if ($has120) { $opt += "switch display to 120Hz (exact 2:1 for 60 FPS)" }
    elseif ($has60) { $opt += "switch display to 60Hz (exact 1:1 for locked 60 FPS)" }
    if ($has240) { $opt += "240Hz (exact 4:1 for 60 FPS)" }
    if ($halfHz -ge 60 -and $halfHz -le 120) { $opt += "stay at ${CurrentHz}Hz and cap at ${halfHz} FPS (exact 2:1)" }
    $altText = if ($opt.Count -gt 0) { $opt -join ' OR ' } else { "enable VRR / G-SYNC / FreeSync if supported" }
    return [PSCustomObject]@{
        IsExact60Sync  = $false
        BestTargetFps  = if ($has60 -or $has120 -or $has240) { 60 } elseif ($halfHz -ge 60 -and $halfHz -le 120) { $halfHz } else { 60 }
        BestRefreshHz  = if ($has120) { 120 } elseif ($has60) { 60 } elseif ($has240) { 240 } else { $CurrentHz }
        Summary        = "${CurrentHz}Hz / 60 FPS = ${ratio} (uneven pulldown judder if VRR/G-SYNC is OFF). Best fix: $altText, or enable VRR/G-SYNC + driver V-Sync ON + ONE FPS cap."
    }
}

function Get-WindowsHdrEnabled {
    try {
        $store = "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers\MonitorDataStore"
        if (Test-Path $store) {
            $monitors = Get-ChildItem $store -ErrorAction SilentlyContinue
            foreach ($m in $monitors) {
                $props = Get-ItemProperty $m.PSPath -ErrorAction SilentlyContinue
                if ($props.HDREnabled -eq 1 -or $props.AdvancedColorEnabled -eq 1) {
                    return $true
                }
            }
        }
    } catch {}
    return $false
}

function Get-GpuInventory {
    $gpus = @()
    $regBase = "HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}"
    if (Test-Path $regBase) {
        Get-ChildItem $regBase -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^\d{4}$' } | ForEach-Object {
            $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
            if ($p.DriverDesc) {
                $vramBytes = 0L
                if ($p.'HardwareInformation.qwMemorySize' -is [int64] -or $p.'HardwareInformation.qwMemorySize' -is [uint64] -or $p.'HardwareInformation.qwMemorySize' -is [int]) {
                    $vramBytes = [int64]$p.'HardwareInformation.qwMemorySize'
                } elseif ($p.'HardwareInformation.MemorySize' -is [byte[]]) {
                    $vramBytes = [int64][BitConverter]::ToUInt32($p.'HardwareInformation.MemorySize', 0)
                } elseif ($p.'HardwareInformation.MemorySize' -is [int] -or $p.'HardwareInformation.MemorySize' -is [int64]) {
                    $vramBytes = [int64]$p.'HardwareInformation.MemorySize'
                }
                $vramGB = [Math]::Round($vramBytes / 1GB, 2)
                $desc = [string]$p.DriverDesc
                $drvVer = [string]$p.DriverVersion
                $isIntegrated = ($desc -match 'Intel.*(UHD|HD Graphics|Iris)|AMD Radeon\(TM\) Graphics|Microsoft Basic Display|Virtual|Remote|VMware|VirtualBox') -or
                                ($desc -match 'Intel\(R\) Arc\(TM\) Graphics')
                $isDiscrete = (-not $isIntegrated) -and ($desc -match 'NVIDIA|GeForce|RTX|GTX|TITAN|Quadro|Radeon RX|Radeon Pro|Radeon R[579]|Radeon HD|Arc\s*[AB]\d{3}|Alchemist|Battlemage')
                $isNvidia = ($desc -match 'NVIDIA|GeForce|RTX|GTX|TITAN|Quadro')
                $isRtx = ($desc -match 'RTX')
                $isAmd = ($desc -match 'AMD|Radeon')
                $shortDrv = ''
                if ($isNvidia -and $drvVer -match '(\d+)\.(\d+)$') {
                    $tail = ($Matches[1] + $Matches[2])
                    if ($tail.Length -ge 5) {
                        $last5 = $tail.Substring($tail.Length - 5)
                        $shortDrv = $last5.Substring(0, 3) + '.' + $last5.Substring(3, 2)
                    }
                }
                $gpus += [PSCustomObject]@{
                    Name          = $desc
                    VramGB        = $vramGB
                    DriverVersion = $drvVer
                    ShortDriver   = $shortDrv
                    IsDiscrete    = $isDiscrete
                    IsNvidia      = $isNvidia
                    IsRtx         = $isRtx
                    IsAmd         = $isAmd
                }
            }
        }
    }

    # Enrich NVIDIA GPU(s) with exact nvidia-smi driver version & memory if present
    $smiExe = $null
    $smiCmd = Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue
    if ($smiCmd) { $smiExe = $smiCmd.Source }
    elseif (Test-Path "$env:ProgramFiles\NVIDIA Corporation\NVSMI\nvidia-smi.exe") {
        $smiExe = "$env:ProgramFiles\NVIDIA Corporation\NVSMI\nvidia-smi.exe"
    }
    if ($smiExe) {
        try {
            $lines = & $smiExe --query-gpu=name,driver_version,memory.total --format=csv,noheader 2>$null
            foreach ($out in $lines) {
                if (-not $out) { continue }
                $parts = $out -split ','
                if ($parts.Count -ge 3) {
                    $nvName = $parts[0].Trim()
                    $nvDrv = $parts[1].Trim()
                    $nvMb = 0.0
                    [double]::TryParse(($parts[2] -replace '[^\d.]', '').Trim(), [ref]$nvMb) | Out-Null
                    $matched = $gpus | Where-Object { $_.IsNvidia -and ($_.Name -like "*$nvName*" -or $nvName -like "*$($_.Name)*") }
                    if (-not $matched) { $matched = $gpus | Where-Object { $_.IsNvidia } }
                    foreach ($g in $matched) {
                        if ($nvDrv) { $g.ShortDriver = $nvDrv }
                        if ($nvMb -gt 0) { $g.VramGB = [Math]::Round($nvMb / 1024, 2) }
                    }
                }
            }
        } catch {}
    }
    return $gpus
}

function Get-NvidiaDrsStatus {
    param([bool]$HasNvidiaGpu)
    $res = [PSCustomObject]@{
        Available             = $false
        GlobalDlssOverride    = $false
        GlobalDlssPresetHex   = ''
        ControlDlssOverride   = 'Inherit'
        ControlMaxFrameRate   = 0
    }
    if (-not $HasNvidiaGpu -or [IntPtr]::Size -ne 8) { return $res }
    try {
        if (-not ('ControlFixNvDrs' -as [type])) {
            $nvSrc = @'
using System;
using System.Runtime.InteropServices;

public class ControlFixNvDrs {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr LoadLibraryW(string lpFileName);
    [DllImport("kernel32.dll", CharSet = CharSet.Ansi)]
    static extern IntPtr GetProcAddress(IntPtr hModule, string procName);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    delegate IntPtr QueryInterfaceDel(uint id);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    delegate int InitDel();
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    delegate int CreateSessDel(out IntPtr hSession);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    delegate int LoadDel(IntPtr hSession);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    delegate int GetBaseDel(IntPtr hSession, out IntPtr hProfile);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl, CharSet = CharSet.Unicode)]
    delegate int FindAppDel(IntPtr hSession, string appName, out IntPtr hProfile, IntPtr pApp);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    delegate int EnumSetDel(IntPtr hSession, IntPtr hProfile, uint startIdx, ref uint count, IntPtr pSettings);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    delegate int DestroyDel(IntPtr hSession);

    const int SETTING_SIZE = 4 + 4096 + 4 + 4 + 4 + 4 + 4 + 4100 + 4100; // NVDRS_SETTING
    const int APP_SIZE = 4 + 4 + 4096 + 4096 + 4096; // NVDRS_APPLICATION_V1

    static string ScanProfile(EnumSetDel enumSet, IntPtr sess, IntPtr prof) {
        IntPtr mem = Marshal.AllocHGlobal(SETTING_SIZE * 128);
        try {
            uint ver = (1u << 16) | (uint)SETTING_SIZE;
            for (int i = 0; i < 128; i++) {
                Marshal.WriteInt32(mem, i * SETTING_SIZE, (int)ver);
            }
            uint cnt = 128;
            if (enumSet(sess, prof, 0, ref cnt, mem) != 0) return "";
            string dlssEn = "-1", dlssPre = "0", fps = "0";
            for (int i = 0; i < (int)cnt; i++) {
                int off = i * SETTING_SIZE;
                uint sid = (uint)Marshal.ReadInt32(mem, off + 4100);
                uint predef = (uint)Marshal.ReadInt32(mem, off + 4112);
                uint val = (uint)Marshal.ReadInt32(mem, off + 8220);
                if (sid == 0x10e41e01) dlssEn = (predef == 0 ? val.ToString() : "-1");
                else if (sid == 0x10e41df3) dlssPre = val.ToString("X");
                else if (sid == 0x10835002 && predef == 0) fps = val.ToString();
            }
            return dlssEn + "|" + dlssPre + "|" + fps;
        } finally { Marshal.FreeHGlobal(mem); }
    }

    public static string Query() {
        IntPtr mod = LoadLibraryW("nvapi64.dll");
        if (mod == IntPtr.Zero) return "";
        IntPtr pQi = GetProcAddress(mod, "nvapi_QueryInterface");
        if (pQi == IntPtr.Zero) return "";
        var qi = (QueryInterfaceDel)Marshal.GetDelegateForFunctionPointer(pQi, typeof(QueryInterfaceDel));
        var init = (InitDel)Marshal.GetDelegateForFunctionPointer(qi(0x0150E828), typeof(InitDel));
        var create = (CreateSessDel)Marshal.GetDelegateForFunctionPointer(qi(0x0694D52E), typeof(CreateSessDel));
        var load = (LoadDel)Marshal.GetDelegateForFunctionPointer(qi(0x375DBD6B), typeof(LoadDel));
        var getBase = (GetBaseDel)Marshal.GetDelegateForFunctionPointer(qi(0xDA8466A0), typeof(GetBaseDel));
        var findApp = (FindAppDel)Marshal.GetDelegateForFunctionPointer(qi(0xEEE566B2), typeof(FindAppDel));
        var enumSet = (EnumSetDel)Marshal.GetDelegateForFunctionPointer(qi(0xAE3039DA), typeof(EnumSetDel));
        var destroy = (DestroyDel)Marshal.GetDelegateForFunctionPointer(qi(0xDAD9CFF8), typeof(DestroyDel));

        if (init() != 0) return "";
        IntPtr sess;
        if (create(out sess) != 0) return "";
        try {
            if (load(sess) != 0) return "";
            string baseInfo = "-1|0|0", appInfo = "-1|0|0";
            IntPtr baseProf;
            if (getBase(sess, out baseProf) == 0) baseInfo = ScanProfile(enumSet, sess, baseProf);
            IntPtr appMem = Marshal.AllocHGlobal(APP_SIZE);
            try {
                Marshal.WriteInt32(appMem, 0, (1 << 16) | APP_SIZE);
                IntPtr appProf;
                if (findApp(sess, "control_dx12.exe", out appProf, appMem) == 0) {
                    appInfo = ScanProfile(enumSet, sess, appProf);
                }
            } finally { Marshal.FreeHGlobal(appMem); }
            return baseInfo + ";" + appInfo;
        } finally { destroy(sess); }
    }
}
'@
            Add-Type -TypeDefinition $nvSrc -ErrorAction SilentlyContinue | Out-Null
        }
        $raw = [ControlFixNvDrs]::Query()
        if ($raw -and $raw -match '^(-?\d+)\|([0-9A-F]+)\|(\d+);(-?\d+)\|([0-9A-F]+)\|(\d+)$') {
            $res.Available = $true
            $res.GlobalDlssOverride = ($Matches[1] -eq '1')
            $res.GlobalDlssPresetHex = '0x' + $Matches[2]
            $res.ControlDlssOverride = switch ($Matches[4]) { '0' { 'OFF' } '1' { 'ON' } default { 'Inherit' } }
            $res.ControlMaxFrameRate = [int]$Matches[6]
        }
    } catch {}
    return $res
}

function Get-HardwareProfile {
    $gpus = Get-GpuInventory
    $primaryGpu = ($gpus | Where-Object { $_.IsDiscrete } | Select-Object -First 1)
    if (-not $primaryGpu) { $primaryGpu = ($gpus | Select-Object -First 1) }
    $hasIntegrated = @($gpus | Where-Object { -not $_.IsDiscrete }).Count -gt 0
    $isHybridLaptop = ($hasIntegrated -and @($gpus | Where-Object { $_.IsDiscrete }).Count -gt 0)
    $hasNvidia = (@($gpus | Where-Object { $_.IsNvidia }).Count -gt 0)
    $nvDrs = Get-NvidiaDrsStatus -HasNvidiaGpu $hasNvidia

    $screen = Get-PrimaryScreenInfo
    $hdrOn = Get-WindowsHdrEnabled
    $cpu = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
    $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
    $ramGB = if ($cs -and $cs.TotalPhysicalMemory) { [Math]::Round($cs.TotalPhysicalMemory / 1GB, 1) } else { 16.0 }

    Add-Type -TypeDefinition $NativeHelpersSource -ErrorAction SilentlyContinue | Out-Null
    $topoRaw = [ControlFixCpuTopo]::GetInfo()
    $topoParts = $topoRaw -split '\|'
    $cpuName = if ($cpu) { [string]$cpu.Name } else { 'Unknown CPU' }
    $cpuMfg = if ($cpu) { [string]$cpu.Manufacturer } else { '' }
    $isIntelCpu = ($cpuMfg -match 'Intel' -or $cpuName -match 'Intel')
    $isAmdDualCcdX3d = ($cpuName -match '(7900|7950|9900|9950)X3D')
    $isArm64 = ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $cpuName -match 'Snapdragon|ARM')
    $isHybridCpu = ($isIntelCpu -and ($topoParts[0] -eq 'HYBRID'))
    $pCoreMask = if ($isHybridCpu) { [uint64]$topoParts[1] } else { 0 }
    $vbsEnabled = $false
    try {
        $hvci = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity' -Name Enabled -ErrorAction SilentlyContinue).Enabled
        $vbsEnabled = ($hvci -eq 1)
    } catch {}

    $mpoVal = $null
    try {
        $mpoVal = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\Dwm" -Name OverlayTestMode -ErrorAction SilentlyContinue).OverlayTestMode
    } catch {}

    $hagsEnabled = $false
    try {
        $hagsVal = (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" -Name HwSchMode -ErrorAction SilentlyContinue).HwSchMode
        $hagsEnabled = ($hagsVal -eq 2)
    } catch {}

    $tdrDelaySec = 2
    try {
        $tdrVal = (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" -Name TdrDelay -ErrorAction SilentlyContinue).TdrDelay
        if ($null -ne $tdrVal -and [int]$tdrVal -gt 0) { $tdrDelaySec = [int]$tdrVal }
    } catch {}

    $gameDvrEnabled = $false
    try {
        $gcsVal = (Get-ItemProperty "HKCU:\System\GameConfigStore" -Name GameDVR_Enabled -ErrorAction SilentlyContinue).GameDVR_Enabled
        $capVal = (Get-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR" -Name AppCaptureEnabled -ErrorAction SilentlyContinue).AppCaptureEnabled
        $gameDvrEnabled = ($gcsVal -eq 1 -or $capVal -eq 1)
    } catch {}

    $audioInjectorServices = @()
    foreach ($svc in (Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Running' })) {
        if ($svc.Name -match '^(Nahimic.*|SS3Svc.*|SSUService|AsusAudioService|AVolute.*)$') {
            $audioInjectorServices += $svc.Name
        }
    }
    $nahimicRunning = ($audioInjectorServices -contains 'NahimicService')

    $activeOverlays = @()
    try {
        $procs = Get-Process -ErrorAction SilentlyContinue | Select-Object -ExpandProperty ProcessName -Unique
        foreach ($rule in @(
            @{ P='NVIDIA Overlay'; L='NVIDIA Overlay (Alt+Z)' },
            @{ P='AMDRSServ'; L='AMD Software Overlay' },
            @{ P='GameBar'; L='Xbox Game Bar' },
            @{ P='Discord'; L='Discord' },
            @{ P='RTSS'; L='RivaTuner (RTSS)' },
            @{ P='RivaTunerStatisticsServer'; L='RivaTuner (RTSS)' },
            @{ P='MSIAfterburner'; L='MSI Afterburner' },
            @{ P='RazerCortex'; L='Razer Cortex' },
            @{ P='RazerSynapse3'; L='Razer Synapse' },
            @{ P='Overwolf'; L='Overwolf' },
            @{ P='Medal'; L='Medal.tv' },
            @{ P='obs64'; L='OBS Studio' },
            @{ P='bdcam'; L='Bandicam' },
            @{ P='wallpaper32'; L='Wallpaper Engine' },
            @{ P='wallpaper64'; L='Wallpaper Engine' },
            @{ P='Nahimic3'; L='Nahimic Injector' },
            @{ P='NahimicSvc64'; L='Nahimic Injector' },
            @{ P='SonicStudio3'; L='ASUS Sonic Studio' },
            @{ P='SS3Svc64'; L='ASUS Sonic Studio' },
            @{ P='SteelSeriesGG'; L='SteelSeries GG / Sonar' }
        )) {
            if ($procs -contains $rule.P -and ($activeOverlays -notcontains $rule.L)) {
                $activeOverlays += $rule.L
            }
        }
    } catch {}

    $winVerLabel = 'Windows'
    $isWin11 = $false
    try {
        $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
        if ($cv) {
            $isWin11 = ([int]$cv.CurrentBuild -ge 22000)
            $winMaj = if ($isWin11) { 'Windows 11' } else { 'Windows 10' }
            $winVerLabel = "$winMaj $($cv.DisplayVersion) (Build $($cv.CurrentBuild))"
        }
    } catch {}

    $pageFileMB = -1
    try {
        $pf = Get-CimInstance Win32_PageFileUsage -ErrorAction SilentlyContinue
        if ($pf) { $pageFileMB = [int](($pf | Measure-Object AllocatedBaseSize -Sum).Sum) }
        else { $pageFileMB = 0 }
    } catch {}

    $vcRuntimeOk = (Test-Path "$env:SystemRoot\System32\vcruntime140.dll") -and (Test-Path "$env:SystemRoot\System32\vcruntime140_1.dll") -and (Test-Path "$env:SystemRoot\System32\msvcp140.dll")

    $powerPlanName = 'Unknown'
    try {
        $psOut = & powercfg /getactivescheme 2>$null
        if ($psOut -match '\(([^)]+)\)\s*$') { $powerPlanName = $Matches[1] }
    } catch {}

    $win11AutoHdrOn = $false
    $win11OptWindowedGamesOn = $false
    try {
        $ugp = (Get-ItemProperty 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' -Name 'DirectXUserGlobalSettings' -ErrorAction SilentlyContinue).DirectXUserGlobalSettings
        if ($ugp -and $ugp -match 'AutoHDREnable=1') { $win11AutoHdrOn = $true }
        if ($isWin11) {
            $win11OptWindowedGamesOn = (-not ($ugp -and $ugp -match 'SwapEffectUpgradeEnable=0'))
        }
    } catch {}

    $oneDriveConflict = $false
    try {
        if ($env:OneDrive) {
            $sf = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' -ErrorAction SilentlyContinue
            $docsDir = [string]$sf.Personal
            $savedDir = [string]$sf.'{4C5C32FF-BB9D-43b0-B5B4-2D72E54EAAA4}'
            if (($docsDir -and $docsDir -like "$($env:OneDrive)*") -or ($savedDir -and $savedDir -like "$($env:OneDrive)*")) {
                $oneDriveConflict = $true
            }
        }
    } catch {}

    $aspect = if ($screen.Height -gt 0) { [Math]::Round($screen.Width / [double]$screen.Height, 2) } else { 1.78 }

    $cfgDx12 = 'Default (System ON)'; $cfgDx11 = 'Default (System ON)'
    try {
        $v12 = (Get-ProcessMitigation -Name "Control_DX12.exe" -ErrorAction SilentlyContinue).CFG.Enable
        if ($v12 -and $v12 -ne 'NOTSET') { $cfgDx12 = [string]$v12 }
        $v11 = (Get-ProcessMitigation -Name "Control_DX11.exe" -ErrorAction SilentlyContinue).CFG.Enable
        if ($v11 -and $v11 -ne 'NOTSET') { $cfgDx11 = [string]$v11 }
    } catch {}

    $onBattery = $false
    try {
        $bat = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($bat -and $bat.BatteryStatus -eq 1) { $onBattery = $true }
    } catch {}

    $syncAdvice = Get-RefreshSyncAdvice -CurrentHz $screen.Hz -SupportedHz $screen.SupportedHz

    return [PSCustomObject]@{
        WindowsVersion          = $winVerLabel
        IsWin11                 = $isWin11
        CpuName               = $cpuName
        CpuCores              = if ($cpu) { [int]$cpu.NumberOfCores } else { 4 }
        CpuThreads            = if ($cpu) { [int]$cpu.NumberOfLogicalProcessors } else { 4 }
        IsIntelCpu            = $isIntelCpu
        IsAmdDualCcdX3d       = $isAmdDualCcdX3d
        IsArm64               = $isArm64
        IsHybridCpu           = $isHybridCpu
        VbsEnabled            = $vbsEnabled
        PCoreMask             = $pCoreMask
        RamGB                 = $ramGB
        PageFileMB            = $pageFileMB
        VcRuntimeOk           = $vcRuntimeOk
        PowerPlanName         = $powerPlanName
        OnBattery             = $onBattery
        Win11AutoHdrOn          = $win11AutoHdrOn
        Win11OptWindowedGamesOn = $win11OptWindowedGamesOn
        OneDriveDocsConflict  = $oneDriveConflict
        PrimaryGpu            = $primaryGpu
        AllGpus               = $gpus
        IsHybridLaptop        = $isHybridLaptop
        ScreenWidth           = $screen.Width
        ScreenHeight          = $screen.Height
        ScreenHz              = $screen.Hz
        SupportedHz           = $screen.SupportedHz
        SyncAdvice            = $syncAdvice
        AspectRatio           = $aspect
        IsUltrawide           = ($aspect -ge 2.2)
        WindowsHdrOn          = $hdrOn
        HagsEnabled           = $hagsEnabled
        TdrDelaySec           = $tdrDelaySec
        GameDvrEnabled        = $gameDvrEnabled
        NahimicRunning        = $nahimicRunning
        AudioInjectorServices = $audioInjectorServices
        ActiveOverlays        = $activeOverlays
        MpoDisabled           = ($mpoVal -eq 5)
        CfgDx12State          = $cfgDx12
        CfgDx11State          = $cfgDx11
        NvDrs                 = $nvDrs
    }
}

function Find-ControlInstallPath {
    param([string]$PreferredPath)
    if ($PreferredPath -and ((Test-Path (Join-Path $PreferredPath 'Control_DX11.exe')) -or (Test-Path (Join-Path $PreferredPath 'Control_DX12.exe')))) {
        return (Resolve-Path $PreferredPath).Path
    }

    $candidates = New-Object System.Collections.Generic.List[string]
    # 1. Steam Registry + libraryfolders.vdf
    try {
        $steamPath = (Get-ItemProperty "HKCU:\Software\Valve\Steam" -ErrorAction SilentlyContinue).SteamPath
        if ($steamPath) {
            $steamPath = $steamPath -replace '/', '\'
            $candidates.Add((Join-Path $steamPath 'steamapps\common\Control'))
            $vdfPaths = @(
                (Join-Path $steamPath 'steamapps\libraryfolders.vdf'),
                (Join-Path $steamPath 'config\libraryfolders.vdf')
            )
            foreach ($vdf in $vdfPaths) {
                if (Test-Path $vdf) {
                    $lines = Get-Content $vdf -ErrorAction SilentlyContinue
                    foreach ($line in $lines) {
                        if ($line -match '"path"\s+"([^"]+)"') {
                            $lib = $Matches[1] -replace '\\\\', '\'
                            $candidates.Add((Join-Path $lib 'steamapps\common\Control'))
                        }
                    }
                }
            }
        }
    } catch {}

    # 2. Common Steam / Epic / GOG paths across local drives
    $drives = Get-PSDrive -PSProvider FileSystem | Select-Object -ExpandProperty Root
    foreach ($d in $drives) {
        $candidates.Add((Join-Path $d 'Program Files (x86)\Steam\steamapps\common\Control'))
        $candidates.Add((Join-Path $d 'SteamLibrary\steamapps\common\Control'))
        $candidates.Add((Join-Path $d 'Program Files\Epic Games\Control'))
        $candidates.Add((Join-Path $d 'Games\Control'))
        $candidates.Add((Join-Path $d 'GOG Games\Control'))
    }

    foreach ($c in ($candidates | Select-Object -Unique)) {
        if ((Test-Path (Join-Path $c 'Control_DX11.exe')) -or (Test-Path (Join-Path $c 'Control_DX12.exe'))) {
            return $c
        }
    }
    return $null
}

function Get-ControlBuildInfo {
    param([string]$InstallDir)
    $exe12 = Join-Path $InstallDir 'Control_DX12.exe'
    $exe11 = Join-Path $InstallDir 'Control_DX11.exe'
    $target = if (Test-Path $exe12) { $exe12 } else { $exe11 }
    $ver = if (Test-Path $target) { (Get-Item $target).VersionInfo.FileVersion } else { 'Unknown' }
    $isV130Plus = ($ver -match '^0\.0\.518' -or (Test-Path (Join-Path $InstallDir 'CheckDXR.dll')))
    $storeType = if (Test-Path (Join-Path $InstallDir 'steam_api64.dll')) { 'Steam' }
                 elseif (Test-Path (Join-Path $InstallDir 'EOSSDK-Win64-Shipping.dll')) { 'Epic Games' }
                 else { 'GOG / Other' }
    return [PSCustomObject]@{
        FileVersion = $ver
        IsV130Plus  = $isV130Plus
        StoreType   = $storeType
    }
}

function Get-VdfAppBlock {
    param([string]$RawText, [string]$AppId)
    $m = [regex]::Match($RawText, "`"$AppId`"\s*\{")
    if (-not $m.Success) { return $null }
    $start = $m.Index + $m.Length
    $depth = 1
    for ($i = $start; $i -lt $RawText.Length; $i++) {
        $ch = $RawText[$i]
        if ($ch -eq '{') { $depth++ }
        elseif ($ch -eq '}') {
            $depth--
            if ($depth -eq 0) { return $RawText.Substring($start, $i - $start) }
        }
    }
    return $null
}

function Get-SteamLaunchOptionStatus {
    $result = [PSCustomObject]@{
        Found                = $false
        SteamRunning         = ($null -ne (Get-Process steam -ErrorAction SilentlyContinue))
        SteamExe             = ''
        LaunchOptions        = ''
        SteamOverlayDisabled = $false
        VdfPaths             = @()
    }
    try {
        $steamReg = Get-ItemProperty "HKCU:\Software\Valve\Steam" -ErrorAction SilentlyContinue
        $steamPath = $steamReg.SteamPath
        if ($steamReg.SteamExe) { $result.SteamExe = ([string]$steamReg.SteamExe -replace '/', '\') }
        if (-not $steamPath) { return $result }
        $steamPath = $steamPath -replace '/', '\'
        $userdata = Join-Path $steamPath 'userdata'
        if (-not (Test-Path $userdata)) { return $result }
        $vdfs = Get-ChildItem $userdata -Filter 'localconfig.vdf' -Recurse -ErrorAction SilentlyContinue
        foreach ($vdf in $vdfs) {
            $raw = Get-Content $vdf.FullName -Raw -ErrorAction SilentlyContinue
            $blk = Get-VdfAppBlock -RawText $raw -AppId '870780'
            if ($blk) {
                $result.Found = $true
                $result.VdfPaths += $vdf.FullName
                if ($blk -match '"LaunchOptions"\s+"((?:\\.|[^"\\])*)"') {
                    $result.LaunchOptions = ($Matches[1] -replace '\\"', '"')
                }
                if ($raw -match '"EnableGameOverlay"\s+"0"' -or $blk -match '"OverlayAppEnable"\s+"0"' -or $blk -match '"DisableOverlay"\s+"1"') {
                    $result.SteamOverlayDisabled = $true
                }
            }
        }
    } catch {}
    return $result
}

function Get-RecommendedSteamLaunchCommand {
    param($Hw, [string]$RecommendedApi)
    $api = if ($RecommendedApi) { $RecommendedApi } else { '-dx12' }
    if ($Hw.IsHybridCpu -and $Hw.PCoreMask -gt 0) {
        $hexMask = [Convert]::ToString([int64]$Hw.PCoreMask, 16).ToUpper()
        return "cmd /c start `"`" /b /wait /affinity $hexMask %command% $api"
    }
    return $api
}

function Remove-DuplicateDesktopShortcuts {
    $removed = @()
    try {
        $desktop = [Environment]::GetFolderPath('Desktop')
        foreach ($lnk in @('Control (DX12 Optimized).lnk', 'Control (DX11 Optimized).lnk')) {
            $p = Join-Path $desktop $lnk
            if (Test-Path $p) {
                Remove-Item $p -Force -ErrorAction Stop
                $removed += $lnk
            }
        }
    } catch {}
    return $removed
}

function Set-WindowsHighPerfGpuPreference {
    param([string]$InstallDir)
    $regPath = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
    $backupFile = Join-Path $BackupRoot 'gpu_prefs_backup.json'
    if (-not (Test-Path $regPath)) { New-Item -Path $regPath -Force | Out-Null }
    New-Item -ItemType Directory -Force -Path $BackupRoot | Out-Null

    $backup = @{}
    if (Test-Path $backupFile) {
        try {
            $parsed = Get-Content $backupFile -Raw | ConvertFrom-Json
            foreach ($p in $parsed.PSObject.Properties) { $backup[$p.Name] = $p.Value }
        } catch {}
    }

    $updated = @()
    foreach ($exeName in @('Control_DX12.exe', 'Control_DX11.exe')) {
        $exePath = Join-Path $InstallDir $exeName
        if (-not (Test-Path $exePath)) { continue }
        $cur = $null
        try { $cur = (Get-ItemProperty $regPath -Name $exePath -ErrorAction Stop).$exePath } catch {}
        if (-not $backup.ContainsKey($exePath)) {
            $backup[$exePath] = if ($null -eq $cur) { '__ABSENT__' } else { [string]$cur }
        }
        $curStr = if ($null -eq $cur) { '' } else { [string]$cur }
        $newStr = if ($curStr -match 'GpuPreference=\d+') {
            [regex]::Replace($curStr, 'GpuPreference=\d+', 'GpuPreference=2')
        } else {
            ($curStr.TrimEnd(';') + $(if ($curStr) { ';GpuPreference=2;' } else { 'GpuPreference=2;' }))
        }
        if ($newStr -ne $curStr) {
            New-ItemProperty -Path $regPath -Name $exePath -Value $newStr -PropertyType String -Force | Out-Null
            $updated += $exeName
        }
    }
    [System.IO.File]::WriteAllText($backupFile, ($backup | ConvertTo-Json -Depth 3), (New-Object System.Text.UTF8Encoding($false)))
    return $updated
}

function Restore-WindowsGpuPreference {
    $regPath = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
    $backupFile = Join-Path $BackupRoot 'gpu_prefs_backup.json'
    if (-not (Test-Path $backupFile) -or -not (Test-Path $regPath)) { return }
    try {
        $parsed = Get-Content $backupFile -Raw | ConvertFrom-Json
        foreach ($p in $parsed.PSObject.Properties) {
            if ($p.Value -eq '__ABSENT__') {
                Remove-ItemProperty -Path $regPath -Name $p.Name -ErrorAction SilentlyContinue
            } else {
                New-ItemProperty -Path $regPath -Name $p.Name -Value ([string]$p.Value) -PropertyType String -Force | Out-Null
            }
        }
        Remove-Item $backupFile -Force -ErrorAction SilentlyContinue
        Write-Host "[OK] Restored Windows High-Performance GPU preferences." -ForegroundColor Green
    } catch {}
}

function Update-VdfStringKeyInBlock {
    param([string]$Block, [string]$Key, [string]$EscapedValue)
    $pat = "(?m)^([ \t]*`"" + [regex]::Escape($Key) + "`"[ \t]+`")((?:\\.|[^`"\\])*)(`")"
    $m = [regex]::Match($Block, $pat)
    if ($m.Success) {
        return $Block.Substring(0, $m.Groups[2].Index) + $EscapedValue + $Block.Substring($m.Groups[2].Index + $m.Groups[2].Length)
    }
    $nl = if ($Block -match "`r`n") { "`r`n" } else { "`n" }
    $indent = "`t`t`t`t`t`t"
    if ($Block -match "(?m)^([ \t]+)`"[A-Za-z0-9_]+`"[ \t]+`"") { $indent = $Matches[1] }
    $trimmedEnd = $Block.TrimEnd("`r", "`n", "`t", " ")
    return $trimmedEnd + $nl + $indent + "`"$Key`"`t`t`"$EscapedValue`"$nl`t`t`t`t`t"
}

function Remove-VdfKeyInBlock {
    param([string]$Block, [string]$Key)
    $pat = "(?m)^[ \t]*`"" + [regex]::Escape($Key) + "`"[ \t]+`"(?:\\.|[^`"\\])*`"[ \t]*\r?\n?"
    return [regex]::Replace($Block, $pat, '')
}

function Set-SteamLocalConfigLaunch {
    param([string[]]$VdfPaths, [string]$LaunchOptionsVal, [bool]$DisableOverlay, [bool]$RestoreMode)
    if (-not $VdfPaths -or $VdfPaths.Count -eq 0) { return $false }
    if ($null -ne (Get-Process steam -ErrorAction SilentlyContinue)) { return $false }

    New-Item -ItemType Directory -Force -Path $BackupRoot | Out-Null
    $updatedAny = $false
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)

    foreach ($vdf in ($VdfPaths | Select-Object -Unique)) {
        if (-not (Test-Path $vdf)) { continue }
        $raw = Get-Content $vdf -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
        if (-not $raw) { continue }

        $m = [regex]::Match($raw, '"870780"\s*\{')
        if (-not $m.Success) { continue }
        $start = $m.Index + $m.Length
        $depth = 1; $end = -1
        for ($i = $start; $i -lt $raw.Length; $i++) {
            if ($raw[$i] -eq '{') { $depth++ }
            elseif ($raw[$i] -eq '}') {
                $depth--
                if ($depth -eq 0) { $end = $i; break }
            }
        }
        if ($end -le $start) { continue }

        $origBlk = $raw.Substring($start, $end - $start)
        $newBlk = $origBlk
        if ($RestoreMode) {
            $newBlk = Update-VdfStringKeyInBlock -Block $newBlk -Key 'LaunchOptions' -EscapedValue ''
            $newBlk = Remove-VdfKeyInBlock -Block $newBlk -Key 'OverlayAppEnable'
            $newBlk = Remove-VdfKeyInBlock -Block $newBlk -Key 'DisableOverlay'
        } else {
            $escaped = ($LaunchOptionsVal -replace '"', '\"')
            $newBlk = Update-VdfStringKeyInBlock -Block $newBlk -Key 'LaunchOptions' -EscapedValue $escaped
            if ($DisableOverlay) {
                $newBlk = Update-VdfStringKeyInBlock -Block $newBlk -Key 'OverlayAppEnable' -EscapedValue '0'
            }
        }

        if ($newBlk -ne $origBlk) {
            $newRaw = $raw.Substring(0, $start) + $newBlk + $raw.Substring($end)
            $openCnt = ([regex]::Matches($newRaw, '\{')).Count
            $closeCnt = ([regex]::Matches($newRaw, '\}')).Count
            if ($openCnt -eq $closeCnt) {
                $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
                Copy-Item $vdf (Join-Path $BackupRoot "localconfig.vdf.$stamp.bak") -Force
                [System.IO.File]::WriteAllText($vdf, $newRaw, $utf8NoBom)
                $updatedAny = $true
            }
        }
    }
    return $updatedAny
}

function Backup-RendererIni {
    param([string]$InstallDir)
    $iniPath = Join-Path $InstallDir 'renderer.ini'
    if (-not (Test-Path $iniPath)) { return $null }

    New-Item -ItemType Directory -Force -Path $BackupRoot | Out-Null
    $gameBackupDir = Join-Path $InstallDir '_control_fixes_backups'
    New-Item -ItemType Directory -Force -Path $gameBackupDir | Out-Null

    $origPkg = Join-Path $BackupRoot 'renderer.ini.original_backup.json'
    $origGame = Join-Path $gameBackupDir 'renderer.ini.original_backup.json'
    if (-not (Test-Path $origPkg)) { Copy-Item $iniPath $origPkg -Force }
    if (-not (Test-Path $origGame)) { Copy-Item $iniPath $origGame -Force }

    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $snapPkg = Join-Path $BackupRoot "renderer.ini.$stamp.bak"
    Copy-Item $iniPath $snapPkg -Force
    return $snapPkg
}

function Select-FolderDialog {
    param([string]$InitialPath = '')
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = "Select your Control game folder (contains Control_DX11.exe / Control_DX12.exe)"
        if ($InitialPath -and (Test-Path $InitialPath)) { $dlg.SelectedPath = $InitialPath }
        $dlg.ShowNewFolderButton = $false
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            return $dlg.SelectedPath
        }
    } catch {}
    return $null
}

function Select-ControlInstallPathInteractive {
    param([string]$AutoDetectedPath)
    Write-Banner "Step 1: Locate Your Control Game Folder"
    Write-Host "How to find it in Steam (takes 5 seconds):" -ForegroundColor Cyan
    Write-Host "  1. Open Steam -> Click 'Control Ultimate Edition'" -ForegroundColor White
    Write-Host "  2. Click the Gear icon (Settings) on the right -> Manage -> Browse local files" -ForegroundColor White
    Write-Host "  3. That opens your game folder (e.g. ...\Steam\steamapps\common\Control)" -ForegroundColor Gray
    Write-Host ""
    if ($AutoDetectedPath) {
        Write-Host "Auto-detected Control folder:" -ForegroundColor Green
        Write-Host "  $AutoDetectedPath" -ForegroundColor White
        Write-Host ""
        Write-Host "  [1] Use this folder (Recommended)" -ForegroundColor White
        Write-Host "  [2] Browse for a different folder (Windows Folder Picker)"
        Write-Host "  [3] Paste a custom folder path manually"
        $sel = Read-Host "`nChoose [1-3] (Enter = 1)"
        if ([string]::IsNullOrWhiteSpace($sel) -or $sel -eq '1') { return $AutoDetectedPath }
        if ($sel -eq '2') {
            $picked = Select-FolderDialog -InitialPath $AutoDetectedPath
            if ($picked -and ((Test-Path (Join-Path $picked 'Control_DX11.exe')) -or (Test-Path (Join-Path $picked 'Control_DX12.exe')))) {
                return $picked
            }
            Write-Host "[!] Selected folder does not contain Control_DX11.exe / Control_DX12.exe." -ForegroundColor Yellow
        }
    } else {
        Write-Host "Control folder was not auto-detected." -ForegroundColor Yellow
        Write-Host "  [1] Open Windows Folder Picker" -ForegroundColor White
        Write-Host "  [2] Paste folder path manually"
        $sel = Read-Host "`nChoose [1-2]"
        if ($sel -eq '1') {
            $picked = Select-FolderDialog
            if ($picked -and ((Test-Path (Join-Path $picked 'Control_DX11.exe')) -or (Test-Path (Join-Path $picked 'Control_DX12.exe')))) {
                return $picked
            }
            Write-Host "[!] Selected folder does not contain Control_DX11.exe / Control_DX12.exe." -ForegroundColor Yellow
        }
    }

    while ($true) {
        $manual = Read-Host "Paste full path to your Control folder (or type Q to quit)"
        if ($manual -match '^[Qq]$') { exit 0 }
        $manual = $manual.Trim('"').Trim()
        if ($manual -and ((Test-Path (Join-Path $manual 'Control_DX11.exe')) -or (Test-Path (Join-Path $manual 'Control_DX12.exe')))) {
            return $manual
        }
        Write-Host "[!] Could not find Control_DX11.exe or Control_DX12.exe in '$manual'. Try again." -ForegroundColor Red
    }
}

function Get-RecommendedPresetName {
    param($Hw)
    $vram = if ($Hw.PrimaryGpu) { $Hw.PrimaryGpu.VramGB } else { 4.0 }
    $isRtx = if ($Hw.PrimaryGpu) { $Hw.PrimaryGpu.IsRtx } else { $false }
    if ($vram -lt 4.5) { return 'MinSpec4GB_DX11' }
    if ($vram -lt 6.5) {
        if ($isRtx) { return 'SmoothPerf_DX12' }
        return 'SmoothPerf_DX11'
    }
    return 'High8GB_DX12'
}

function Get-ScaledRenderResolution {
    param([int]$OutW, [int]$OutH, [double]$Scale)
    if ($Scale -ge 0.99) { return @($OutW, $OutH) }
    $rw = [int]([Math]::Round(($OutW * $Scale) / 8.0) * 8)
    $rh = [int]([Math]::Round(($OutH * $Scale) / 8.0) * 8)
    if ($OutW -eq 1920 -and $OutH -eq 1080) {
        if ([Math]::Abs($Scale - 0.8333) -lt 0.02)     { $rw = 1600; $rh = 900 }
        elseif ([Math]::Abs($Scale - 0.75) -lt 0.02)   { $rw = 1440; $rh = 810 }
        elseif ([Math]::Abs($Scale - 0.6667) -lt 0.02) { $rw = 1280; $rh = 720 }
    }
    return @($rw, $rh)
}

function Get-PresetMeta {
    param([string]$PresetName, $Hw)
    $outW = $Hw.ScreenWidth
    $outH = $Hw.ScreenHeight
    $allowHdr = if ($Hw.WindowsHdrOn) { 1 } else { 0 }
    $vram = if ($Hw.PrimaryGpu) { $Hw.PrimaryGpu.VramGB } else { 4.0 }
    $isRtx = if ($Hw.PrimaryGpu) { $Hw.PrimaryGpu.IsRtx } else { $false }
    # On 1080p displays, CNN (true) prevents alpha-dither hair fizzle; at 1440p/4K with >=7.5GB VRAM, Transformer (false) excels
    $useLegacyDlss = (-not ($isRtx -and $outH -ge 1440 -and $vram -ge 7.5))

    # Full v1.30 schema defaults + base stability fixes (Borderless=1, Fullscreen=2, Window=0)
    $base = [ordered]@{
        objectType                         = 'rend::UserRendererSettings'
        objectVersion                      = 22
        m_iOutputResolutionX               = $outW
        m_iOutputResolutionY               = $outH
        m_iRenderResolutionX               = $outW
        m_iRenderResolutionY               = $outH
        m_iLastWindowSizeX                 = 0
        m_iLastWindowSizeY                 = 0
        m_eWindowMode                      = 1          # Borderless (0=Window, 1=Borderless, 2=Fullscreen)
        m_eVSync                           = 0          # Avoid 120/144Hz half-rate stutter; cap via GPU driver
        m_bFilmGrain                       = $false     # Stops TAA/DLSS ghosting & film noise
        m_bVignette                        = $false     # Cleaner visibility in dark sectors
        m_bDepthOfField                    = $false     # Sharper distant clarity
        m_eVolumeLightQuality              = 1          # Medium avoids coarse fog blocks & edge aura
        m_eVolumetricSpotLightQuality      = 0
        m_eShadowResolutionQuality         = 1          # High removes jagged shadow creases
        m_eShadowFilteringQuality          = 1          # High smooths contact shadows
        m_eTextureResolution               = 1
        m_eTextureFilteringQuality         = 2
        m_eLodDetail                       = 2          # Ultra removes stepped low-poly rock silhouettes
        m_eSSAOQuality                     = 1
        m_eSSRQuality                      = 0
        m_eEffectQuality                   = 1
        m_eFoliageQuality                  = 0
        m_eMotionBlur                      = 0          # Stops smearing/trailing
        m_eGIQuality                       = 0
        m_eMSAAQuality                     = 0          # Disabled (heavy & unneeded with TAA/DLSS)
        m_eRTReflectionQuality             = 0
        m_eRTTransparentQuality            = 0
        m_eRTIndirectDiffuseQuality        = 0
        m_eRTSpotContactShadowQuality      = 0
        m_eRTDebrisQuality                 = 0
        m_iRTSamplesCount                  = 1
        m_eDLSSQuality                     = 0
        m_eSDFQuality                      = 0
        m_eBuffersQuality                  = 1
        m_ePostProcessQuality              = 1          # High prevents low-res silhouette edge bleed
        m_eAllowHDR                        = $allowHdr  # Strictly match Windows HDR state
        m_eHDRPreset                       = if ($allowHdr -eq 1) { 2 } else { 0 }
        m_fHDRPaperWhiteNits               = 203.0
        m_fHDRUIPaperWhiteNits             = 203.0
        m_fHDRMaxNitsOverride              = -1.0
        m_bForceSRGBSDRDisplayEncoding     = $false
        m_fFOVMultiplier                   = 1.0
        m_bSkipIntroVideos                 = $true
        m_bUncapFPS                        = $false
        m_fUltrawideMaxCameraNearReduction = 0.75
        m_bDLSSConservativeMipBias         = $false
        m_bDLSSLegacyModel                 = $useLegacyDlss
    }

    switch ($PresetName) {
        'SmoothPerf_DX12' {
            if ($isRtx) {
                $res = Get-ScaledRenderResolution -OutW $outW -OutH $outH -Scale 0.8333
                $base.m_iRenderResolutionX = $res[0]
                $base.m_iRenderResolutionY = $res[1]
                $base.m_eDLSSQuality = 1            # 83.3% DLSS SR (1600x900 on 1080p): crisp hair & edges, ~31% lighter than native
                $base.m_bDLSSLegacyModel = $useLegacyDlss
            } else {
                $res = Get-ScaledRenderResolution -OutW $outW -OutH $outH -Scale 0.85
                $base.m_iRenderResolutionX = $res[0]
                $base.m_iRenderResolutionY = $res[1]
                $base.m_eDLSSQuality = 0
            }
            $base.m_eTextureResolution = if ($vram -ge 7.5) { 2 } else { 1 }  # Prevents 6GB DX12 pool collapse
            $base.m_eTextureFilteringQuality = 2
            $base.m_eLodDetail = 2
            $base.m_eShadowResolutionQuality = 1
            $base.m_eShadowFilteringQuality = 1
            $base.m_eVolumeLightQuality = 1
            $base.m_eVolumetricSpotLightQuality = 1
            $base.m_eSSAOQuality = 1
            $base.m_eSSRQuality = 0
            $base.m_eGIQuality = 0
            $base.m_eEffectQuality = 1
            $base.m_eFoliageQuality = 1
            $base.m_eBuffersQuality = 1
            $base.m_ePostProcessQuality = 1
            $api = '-dx12'
            $desc = 'Smooth 60 FPS Best Visuals (DX12 + 83% DLSS Anti-Fizzle, Ultra LOD, High Shadows, SpotLights/Foliage ON, Cool Temps)'
        }
        'SmoothPerf_DX11' {
            $scale = if ($vram -lt 2.5) { 0.70 } elseif ($vram -lt 3.5) { 0.75 } elseif ($vram -lt 4.5) { 0.85 } else { 1.0 }
            $res = Get-ScaledRenderResolution -OutW $outW -OutH $outH -Scale $scale
            $base.m_iRenderResolutionX = $res[0]
            $base.m_iRenderResolutionY = $res[1]
            $base.m_eDLSSQuality = 0
            $base.m_eTextureResolution = if ($vram -ge 5.5) { 2 } else { 1 }  # High safe on DX11 >=6GB
            $base.m_eTextureFilteringQuality = 2
            $base.m_eLodDetail = 2
            $base.m_eShadowResolutionQuality = 1
            $base.m_eShadowFilteringQuality = 1
            $base.m_eVolumeLightQuality = 1
            $base.m_eVolumetricSpotLightQuality = 1
            $base.m_eSSAOQuality = 1
            $base.m_eSSRQuality = 0                 # Stops DX11 reflection grain & mid-game blackout glitch
            $base.m_eGIQuality = 0
            $base.m_eEffectQuality = 1
            $base.m_eFoliageQuality = 1
            $base.m_eBuffersQuality = 1
            $base.m_ePostProcessQuality = 1
            $api = '-dx11'
            $desc = 'Smooth 60 FPS Best Visuals (DX11 Native, Zero DX12 Texture/DLSS Ringing Bug, High Textures, SpotLights/Foliage ON)'
        }
        'MinSpec4GB_DX11' {
            $scale = if ($vram -lt 3.5) { 0.75 } else { 0.85 }
            $res = Get-ScaledRenderResolution -OutW $outW -OutH $outH -Scale $scale
            $base.m_iRenderResolutionX = $res[0]
            $base.m_iRenderResolutionY = $res[1]
            $base.m_eDLSSQuality = 0
            $base.m_eTextureResolution = 1          # Medium (much sharper than Low 0, fits 4GB)
            $base.m_eTextureFilteringQuality = 1
            $base.m_eLodDetail = 1
            $base.m_eShadowResolutionQuality = 0
            $base.m_eShadowFilteringQuality = 0
            $base.m_eVolumeLightQuality = 0
            $base.m_eVolumetricSpotLightQuality = 0
            $base.m_eSSAOQuality = 1
            $base.m_eSSRQuality = 0
            $base.m_eGIQuality = 0
            $base.m_eEffectQuality = 1
            $base.m_eFoliageQuality = 0
            $base.m_eBuffersQuality = 1
            $base.m_ePostProcessQuality = 0
            $api = '-dx11'
            $desc = '3-4GB / Min-Spec Safe (DX11, Medium Textures, Scaled Render Res)'
        }
        'Balanced6GB_DX12' {
            if ($isRtx) {
                $res = Get-ScaledRenderResolution -OutW $outW -OutH $outH -Scale 0.8333
                $base.m_iRenderResolutionX = $res[0]
                $base.m_iRenderResolutionY = $res[1]
                $base.m_eDLSSQuality = 1
                $base.m_bDLSSLegacyModel = $useLegacyDlss
            } else {
                $res = Get-ScaledRenderResolution -OutW $outW -OutH $outH -Scale 0.85
                $base.m_iRenderResolutionX = $res[0]
                $base.m_iRenderResolutionY = $res[1]
                $base.m_eDLSSQuality = 0
            }
            $base.m_eTextureResolution = 1          # CRITICAL: Medium prevents 6GB DX12 pool collapse
            $base.m_eTextureFilteringQuality = 2
            $base.m_eLodDetail = 2
            $base.m_eShadowResolutionQuality = 1
            $base.m_eShadowFilteringQuality = 1
            $base.m_eVolumeLightQuality = 1
            $base.m_eVolumetricSpotLightQuality = 0
            $base.m_eSSAOQuality = 1
            $base.m_eSSRQuality = 1
            $base.m_eGIQuality = 1
            $base.m_eEffectQuality = 1
            $base.m_eFoliageQuality = 1
            $base.m_eBuffersQuality = 1
            $base.m_ePostProcessQuality = 1
            $api = '-dx12'
            $desc = '6GB VRAM Balanced (DX12 + 83% DLSS, Medium Textures, High Shadows/LOD, RT Off, Overlay Safe)'
        }
        'VanillaSafe6GB_DX11' {
            $base.m_eDLSSQuality = 0
            $base.m_eTextureResolution = 2          # High textures safe on DX11 >=6GB (no DX12 pool bug)
            $base.m_eTextureFilteringQuality = 2
            $base.m_eLodDetail = 2
            $base.m_eShadowResolutionQuality = 1
            $base.m_eShadowFilteringQuality = 1
            $base.m_eVolumeLightQuality = 1
            $base.m_eVolumetricSpotLightQuality = 0
            $base.m_eSSAOQuality = 1
            $base.m_eSSRQuality = 0
            $base.m_eGIQuality = 1
            $base.m_eEffectQuality = 1
            $base.m_eFoliageQuality = 1
            $base.m_eBuffersQuality = 1
            $base.m_ePostProcessQuality = 1
            $api = '-dx11'
            $desc = '6GB Pure-Vanilla Fallback (DX11, High Textures, Native Res, No Streaming Bug)'
        }
        'High8GB_DX12' {
            if ($isRtx) {
                $res = Get-ScaledRenderResolution -OutW $outW -OutH $outH -Scale 0.8333
                $base.m_iRenderResolutionX = $res[0]
                $base.m_iRenderResolutionY = $res[1]
                $base.m_eDLSSQuality = 1
                $base.m_bDLSSLegacyModel = $useLegacyDlss
            } else {
                $base.m_eDLSSQuality = 0
            }
            $base.m_eTextureResolution = if ($vram -ge 10) { 3 } else { 2 }
            $base.m_eTextureFilteringQuality = 2
            $base.m_eLodDetail = 2
            $base.m_eShadowResolutionQuality = 2
            $base.m_eShadowFilteringQuality = 2
            $base.m_eVolumeLightQuality = 1         # Optimal raster/quality balance
            $base.m_eVolumetricSpotLightQuality = 1
            $base.m_eSSAOQuality = 1
            $base.m_eSSRQuality = 2
            $base.m_eGIQuality = 1
            $base.m_eEffectQuality = 2
            $base.m_eFoliageQuality = 2
            $base.m_eBuffersQuality = 1
            $base.m_ePostProcessQuality = 1
            $api = '-dx12'
            $desc = '8GB+ High Quality (DX12, High/Ultra Textures, Optimized Volumetrics)'
        }
        'HighRT8GB_DX12' {
            if ($isRtx) {
                $res = Get-ScaledRenderResolution -OutW $outW -OutH $outH -Scale 0.75
                $base.m_iRenderResolutionX = $res[0]
                $base.m_iRenderResolutionY = $res[1]
                $base.m_eDLSSQuality = 1
                $base.m_bDLSSLegacyModel = $useLegacyDlss
            } else {
                $base.m_eDLSSQuality = 0
            }
            $base.m_eTextureResolution = 2
            $base.m_eTextureFilteringQuality = 2
            $base.m_eLodDetail = 2
            $base.m_eShadowResolutionQuality = 1
            $base.m_eShadowFilteringQuality = 1
            $base.m_eVolumeLightQuality = 1
            $base.m_eVolumetricSpotLightQuality = 0
            $base.m_eSSAOQuality = 1
            $base.m_eSSRQuality = 1
            $base.m_eGIQuality = 1
            $base.m_eEffectQuality = 1
            $base.m_eFoliageQuality = 1
            $base.m_eBuffersQuality = 1
            $base.m_ePostProcessQuality = 1
            $base.m_eRTReflectionQuality = 1        # Opaque RT reflections only (best RT ROI)
            $api = '-dx12'
            $desc = '8GB+ RTX Opaque Reflections (DX12 + DLSS Quality, High Textures)'
        }
        'NativeDLAA_DX12' {
            $base.m_iRenderResolutionX = $outW
            $base.m_iRenderResolutionY = $outH
            $base.m_eDLSSQuality = if ($isRtx) { 1 } else { 0 }  # 100% Native DLAA on RTX / Native TAA otherwise
            $base.m_bDLSSLegacyModel = (-not ($isRtx -and $vram -ge 7.5))
            $base.m_eTextureResolution = if ($vram -ge 7.5) { 2 } else { 1 }
            $base.m_eTextureFilteringQuality = 2
            $base.m_eLodDetail = 2
            $base.m_eShadowResolutionQuality = 1
            $base.m_eShadowFilteringQuality = 1
            $base.m_eVolumeLightQuality = 1
            $base.m_eVolumetricSpotLightQuality = 0
            $base.m_eSSAOQuality = 1
            $base.m_eSSRQuality = 0
            $base.m_eGIQuality = 0
            $base.m_eEffectQuality = 1
            $base.m_eFoliageQuality = 0
            $base.m_eBuffersQuality = 1
            $base.m_ePostProcessQuality = 1
            $api = '-dx12'
            $desc = '100% Native DLAA Clarity (DX12 Zero-Upscaling Anti-Ghosting, High Shadows/LOD, Medium Volumetrics)'
        }
    }

    return [PSCustomObject]@{
        Name           = $PresetName
        RecommendedApi = $api
        Description    = $desc
        Settings       = $base
    }
}

function Update-RendererIni {
    param([string]$InstallDir, [System.Collections.IDictionary]$Updates)
    $iniPath = Join-Path $InstallDir 'renderer.ini'
    $data = [ordered]@{}
    if (Test-Path $iniPath) {
        $raw = Get-Content $iniPath -Raw -Encoding UTF8
        $parsed = $raw | ConvertFrom-Json
        foreach ($prop in $parsed.PSObject.Properties) {
            $data[$prop.Name] = $prop.Value
        }
    }

    foreach ($k in $Updates.Keys) {
        $data[$k] = $Updates[$k]
    }

    # Normalize indentation cleanly to Remedy's single-tab JSON format (handles PS 5.1 4-space & PS 7 2-space)
    $rawJson = $data | ConvertTo-Json -Depth 5
    $indentUnit = 4
    if ($rawJson -match '(?m)^( +)"') { $indentUnit = $Matches[1].Length }
    $json = [regex]::Replace($rawJson, '(?m)^ +', {
        param($m)
        "`t" * [int][Math]::Ceiling($m.Value.Length / [double]$indentUnit)
    })
    $json = [regex]::Replace($json, '(?m)^(\t*"[^"]+":)  ', '$1 ')
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($iniPath, $json, $utf8NoBom)
    return $iniPath
}

function Clear-StaleLsaoCache {
    param([string]$InstallDir, [int]$RenderW, [int]$RenderH)
    $lsaoDir = Join-Path $InstallDir 'LSAO'
    if (-not (Test-Path $lsaoDir)) { return @() }
    $keepName = "cache_${RenderW}x${RenderH}"
    $removed = @()
    Get-ChildItem $lsaoDir -Directory -Filter 'cache_*' -ErrorAction SilentlyContinue | ForEach-Object {
        if ($_.Name -ne $keepName) {
            try {
                Remove-Item $_.FullName -Recurse -Force -ErrorAction Stop
                $removed += $_.Name
            } catch {}
        }
    }
    return $removed
}

function New-OptimizedLaunchers {
    param([string]$InstallDir, $Hw, [switch]$DesktopShortcuts)
    New-Item -ItemType Directory -Force -Path $LaunchersDir | Out-Null

    $launcherPs1 = Join-Path $LaunchersDir 'Launch-Control-Optimized.ps1'
    $launcherContent = @'
param(
    [ValidateSet('dx12', 'dx11')]
    [string]$Api = 'dx12',
    [string]$InstallDir = '',
    [uint64]$PCoreMask = 0
)
$ErrorActionPreference = 'SilentlyContinue'

function Get-PCores {
    try {
        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Collections.Generic;
public class LaunchCpuTopo {
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool GetLogicalProcessorInformationEx(int RelationshipType, IntPtr Buffer, ref uint ReturnedLength);
    public static ulong GetMask() {
        uint len = 0;
        GetLogicalProcessorInformationEx(0, IntPtr.Zero, ref len);
        if (len == 0) return 0;
        IntPtr buf = Marshal.AllocHGlobal((int)len);
        try {
            if (!GetLogicalProcessorInformationEx(0, buf, ref len)) return 0;
            int offset = 0;
            var cores = new List<Tuple<byte, ulong>>();
            byte maxEff = 0; byte minEff = 255;
            while (offset < len) {
                int rel = Marshal.ReadInt32(buf, offset);
                int size = Marshal.ReadInt32(buf, offset + 4);
                if (size <= 0) break;
                if (rel == 0 && offset + 40 <= len) {
                    byte eff = Marshal.ReadByte(buf, offset + 9);
                    ushort grpCount = (ushort)Marshal.ReadInt16(buf, offset + 30);
                    if (grpCount >= 1) {
                        ulong mask = unchecked((ulong)Marshal.ReadIntPtr(buf, offset + 32).ToInt64());
                        cores.Add(Tuple.Create(eff, mask));
                        if (eff > maxEff) maxEff = eff;
                        if (eff < minEff) minEff = eff;
                    }
                }
                offset += size;
            }
            if (cores.Count == 0 || maxEff == minEff) return 0;
            ulong pMask = 0;
            foreach (var c in cores) if (c.Item1 == maxEff) pMask |= c.Item2;
            return pMask;
        } finally { Marshal.FreeHGlobal(buf); }
    }
}
"@ -ErrorAction SilentlyContinue | Out-Null
        return [LaunchCpuTopo]::GetMask()
    } catch { return 0 }
}

if (-not $InstallDir -or -not (Test-Path $InstallDir)) {
    $steamReg = (Get-ItemProperty "HKCU:\Software\Valve\Steam" -ErrorAction SilentlyContinue).SteamPath
    if ($steamReg) {
        $cand = Join-Path ($steamReg -replace '/', '\') 'steamapps\common\Control'
        if (Test-Path $cand) { $InstallDir = $cand }
    }
}
if ($PCoreMask -eq 0) { $PCoreMask = Get-PCores }

$targetExeName = if ($Api -eq 'dx11') { 'Control_DX11.exe' } else { 'Control_DX12.exe' }
$targetExePath = if ($InstallDir) { Join-Path $InstallDir $targetExeName } else { '' }
$isSteam = ($InstallDir -and (Test-Path (Join-Path $InstallDir 'steam_api64.dll')))
$steamRunning = ($null -ne (Get-Process steam -ErrorAction SilentlyContinue))

Write-Host "Starting Control ($($Api.ToUpper()))..." -ForegroundColor Cyan
if ($isSteam -and $steamRunning) {
    $steamReg = (Get-ItemProperty "HKCU:\Software\Valve\Steam" -ErrorAction SilentlyContinue).SteamPath
    $hasMatchingOpt = $false
    if ($steamReg) {
        $vdfs = Get-ChildItem (Join-Path ($steamReg -replace '/', '\') 'userdata') -Filter 'localconfig.vdf' -Recurse -ErrorAction SilentlyContinue
        foreach ($v in $vdfs) {
            $raw = Get-Content $v.FullName -Raw -ErrorAction SilentlyContinue
            $m = [regex]::Match($raw, '"870780"\s*\{')
            if ($m.Success) {
                $start = $m.Index + $m.Length; $depth = 1; $blk = ''
                for ($i = $start; $i -lt $raw.Length; $i++) {
                    if ($raw[$i] -eq '{') { $depth++ }
                    elseif ($raw[$i] -eq '}') { $depth--; if ($depth -eq 0) { $blk = $raw.Substring($start, $i - $start); break } }
                }
                if ($blk -match '"LaunchOptions"\s+"((?:\\.|[^"\\])*)"' -and (($Matches[1] -replace '\\"', '"') -match "(?i)(?:^|\s)-$Api(?:\s|$)")) {
                    $hasMatchingOpt = $true
                }
            }
        }
    }
    if ($hasMatchingOpt) {
        Start-Process "steam://rungameid/870780"
    } else {
        Write-Host "TIP: Set Steam Launch Options for Control to -$Api so Steam Play skips the DX popup." -ForegroundColor Yellow
        if ($targetExePath -and (Test-Path $targetExePath)) {
            # Scope SteamAppId in child environment only so SteamAPI_RestartAppIfNecessary does not bounce to Steam's default flag
            $env:SteamAppId = '870780'
            $env:SteamGameId = '870780'
            Start-Process -FilePath $targetExePath -WorkingDirectory $InstallDir
        } else {
            Start-Process "steam://rungameid/870780"
        }
    }
} elseif ($isSteam -and -not $steamRunning) {
    Write-Host "Steam is not running; launching via Steam URI (may take extra seconds)..." -ForegroundColor Yellow
    Start-Process "steam://rungameid/870780"
} elseif ($targetExePath -and (Test-Path $targetExePath)) {
    Start-Process -FilePath $targetExePath -WorkingDirectory $InstallDir
} else {
    Start-Process "steam://rungameid/870780"
}

if ($PCoreMask -gt 0) {
    Write-Host "Waiting for game process to apply Hybrid CPU P-Core affinity (Mask: $PCoreMask)..." -ForegroundColor Gray
    $deadline = (Get-Date).AddSeconds(45)
    $applied = $false
    while ((Get-Date) -lt $deadline) {
        $proc = Get-Process Control_DX12, Control_DX11 -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($proc) {
            try {
                $proc.ProcessorAffinity = [IntPtr][int64]$PCoreMask
                Write-Host "Applied P-Core affinity to $($proc.ProcessName) (PID $($proc.Id)) - prevents E-core crashes!" -ForegroundColor Green
                $applied = $true
                break
            } catch {}
        }
        Start-Sleep -Milliseconds 750
    }
    if (-not $applied) {
        Write-Host "Game window did not initialize within 45s; skipping affinity." -ForegroundColor Yellow
    }
}
'@
    [System.IO.File]::WriteAllText($launcherPs1, $launcherContent, (New-Object System.Text.UTF8Encoding($false)))

    foreach ($api in @('dx12', 'dx11')) {
        $batPath = Join-Path $LaunchersDir ("Launch Control ($($api.ToUpper()) Optimized).bat")
        $bat = "@echo off`r`npowershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0Launch-Control-Optimized.ps1`" -Api $api -InstallDir `"$InstallDir`" -PCoreMask $($Hw.PCoreMask)`r`n"
        [System.IO.File]::WriteAllText($batPath, $bat, [System.Text.Encoding]::ASCII)
    }

    if ($DesktopShortcuts) {
        $desktop = [Environment]::GetFolderPath('Desktop')
        $wsh = New-Object -ComObject WScript.Shell
        foreach ($api in @('dx12', 'dx11')) {
            $lnkPath = Join-Path $desktop ("Control ($($api.ToUpper()) Optimized).lnk")
            $s = $wsh.CreateShortcut($lnkPath)
            $s.TargetPath = 'powershell.exe'
            $s.Arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$launcherPs1`" -Api $api -InstallDir `"$InstallDir`" -PCoreMask $($Hw.PCoreMask)"
            $exeIcon = Join-Path $InstallDir ("Control_$($api.ToUpper()).exe")
            if (Test-Path $exeIcon) { $s.IconLocation = "$exeIcon,0" }
            $s.WorkingDirectory = $InstallDir
            $s.Description = "Launch Control ($($api.ToUpper())) with Hybrid CPU P-Core Optimization"
            $s.Save()
        }
    }
}

function Get-InstallDiskMediaType {
    param([string]$InstallDir)
    if (-not $InstallDir -or $InstallDir.Length -lt 2 -or $InstallDir[1] -ne ':') { return 'Unknown' }
    try {
        $drv = $InstallDir.Substring(0, 1)
        $part = Get-Partition -DriveLetter $drv -ErrorAction Stop | Select-Object -First 1
        if ($part -and $part.DiskNumber -ne $null) {
            $phys = Get-PhysicalDisk -ErrorAction Stop | Where-Object { $_.DeviceId -eq [string]$part.DiskNumber } | Select-Object -First 1
            if ($phys -and $phys.MediaType -and $phys.MediaType -ne 'Unspecified') {
                return [string]$phys.MediaType
            }
            $disk = Get-Disk -Number $part.DiskNumber -ErrorAction SilentlyContinue
            if ($disk -and $disk.BusType -eq 'NVMe') { return 'SSD' }
        }
    } catch {}
    return 'Unknown'
}

function Write-DiagnosticReport {
    param($Hw, [string]$InstallDir, $Build, $SteamOpt, $PresetMeta, [string]$BackupFile)
    $gpuLines = if ($Hw.AllGpus -and $Hw.AllGpus.Count -gt 0) {
        ($Hw.AllGpus | ForEach-Object {
            "  - $($_.Name) | VRAM: $($_.VramGB) GB | Driver: $($_.DriverVersion)" + $(if ($_.ShortDriver) { " ($($_.ShortDriver))" } else { "" })
        }) -join "`r`n"
    } else {
        "  - No GPU entries detected via display registry."
    }

    $warnings = @()
    $gpuName = if ($Hw.PrimaryGpu) { $Hw.PrimaryGpu.Name } else { '' }
    $diskMedia = Get-InstallDiskMediaType -InstallDir $InstallDir
    $hasAwe = ($InstallDir -and (Test-Path -LiteralPath (Join-Path $InstallDir 'AWEData')))
    $hasFoundation = ($InstallDir -and (Test-Path -LiteralPath (Join-Path $InstallDir 'TheFoundationData')))
    $editionTag = if ($hasAwe -and $hasFoundation) { 'Ultimate Edition (Foundation + AWE)' } else { 'Base / Partial DLC' }
    if ($Hw.IsHybridLaptop) {
        $warnings += "[i] Hybrid MUX / Optimus laptop detected (GpuPreference=2 applies ONLY on dual-GPU hybrid laptops, never single-GPU desktops): If LiveKernelEvent 1b8 black screens occur with Automatic Display Switching, set Display Mode to Optimus or Dedicated GPU Only and apply the Windows MPO tweak."
    }
    if ($gpuName -match 'RTX\s*50\d{2}') {
        $warnings += "[!] RTX 50-Series (Blackwell) GPU detected ($gpuName): Known DX12 Ray Tracing launch/save-load crashes occur on some drivers (especially RT Reflections & Transparent Reflections). Fix: disable BOTH DLSS + RT in Main Menu -> load save -> re-enable in-game; keep MSAA=0; lower RT bounces (8 -> 3); try NVIDIA Studio Driver or rollback (580.88 / 595.79 / 610.88 / 616.92); clear DX shader cache; or test HAGS/ReBAR OFF."
    } elseif ($gpuName -match 'RTX\s*40\d{2}') {
        $warnings += "[i] RTX 40-Series GPU detected ($gpuName): Cap FPS <= your monitor refresh rate (60-96 FPS if mouse-pan feels rough or >1000 Hz mouse). If DX12 RT+DLSS crashes on load: disable BOTH DLSS + RT in Main Menu -> load save -> re-enable in-game; keep MSAA=0; lower RT bounces (8 -> 3); try Studio Driver or rollback (580.88 / 595.79 / 610.88 / 616.92); clear DX shader cache; or test HAGS OFF / -dx11."
    } elseif ($gpuName -match 'RTX\s*30\d{2}') {
        $warnings += "[i] RTX 30-Series GPU detected ($gpuName): If DX12 RT+DLSS crashes on launch or save load, disable BOTH DLSS + RT in Main Menu -> load save -> re-enable in-game; keep MSAA=0; clear DX shader cache; or test Studio Driver / rollback (610.88 / 595.79 / 580.88)."
    }
    if ($Hw.PrimaryGpu -and $Hw.PrimaryGpu.IsAmd) {
        $warnings += "[i] AMD Radeon GPU detected ($gpuName): DLSS is disabled (m_eDLSSQuality=0). If you see 1-second freezes or frame-pacing stutters, disable AMD Fluid Motion Frames (AFMF), Anti-Lag, Chill, and Enhanced Sync per-game in Adrenalin Software, reset shader cache, test -dx11, or switch Borderless -> Fullscreen (helps some RX 7900 XT mouse-pan stutters)."
        if ($Hw.HagsEnabled) {
            $warnings += "[!] Windows HAGS (Hardware-Accelerated GPU Scheduling) is ON: disable HAGS in Windows Graphics Settings if Adrenalin timeouts or DX12 stutters occur, or use -dx11."
        }
    } elseif ($Hw.HagsEnabled -and $gpuName -match 'RTX\s*(40|50)\d{2}') {
        $warnings += "[i] Windows HAGS is ON: if hard freezes occur on RTX 40/50 DX12 + RT, test disabling HAGS in Windows Graphics Settings and rebooting."
    } elseif ($gpuName -match 'GTX\s*(7|9|10|16)\d{2}') {
        $warnings += "[i] NVIDIA GTX (non-RTX) GPU detected ($gpuName): Use DX11 (-dx11) for faster native raster & zero DX12 texture-pool bug."
    }
    if ($Hw.PrimaryGpu -and (-not $Hw.PrimaryGpu.IsDiscrete) -and $Hw.PrimaryGpu.VramGB -le 2.5) {
        $warnings += "[i] Integrated GPU detected ($gpuName): Use MinSpec4GB_DX11 (70% scaled resolution, SSR Off); dual-channel system RAM significantly improves iGPU FPS."
    }
    if ($Hw.IsAmdDualCcdX3d) {
        $warnings += "[i] AMD Dual-CCD X3D CPU detected ($($Hw.CpuName)): KEEP Xbox Game Bar ENABLED (required for AMD 3D V-Cache core parking) — disable Background AppCapture recording ONLY (Script #3 respects this automatically)."
    }
    if ($Hw.IsArm64) {
        $warnings += "[!] Windows ARM64 CPU detected ($($Hw.CpuName)): Control runs under x64 emulation; prefer -dx11 and expect initial shader translation hitches."
    }
    if ($Hw.VbsEnabled) {
        $warnings += "[i] Windows Core Isolation / Memory Integrity (VBS/HVCI) is ON: if severe CPU micro-stutters persist after CFG Off, test performance with Memory Integrity off."
    }
    if ($InstallDir -match 'WindowsApps|XboxGames') {
        $warnings += "[i] Microsoft Store / Game Pass path detected: WindowsApps sandboxing restricts proxy DLLs (ControlTexturePoolGuard); renderer.ini tweaks still work normally."
    }
    if ($gpuName -match 'Arc\s*[AB]\d{3}|Alchemist|Battlemage') {
        $warnings += "[i] Intel Arc GPU detected ($gpuName): Ensure Resizable BAR (ReBAR) is ENABLED in BIOS and keep Arc drivers updated for Northlight DX12."
    }
    if ($diskMedia -eq 'HDD') {
        $warnings += "[!] Control appears to be installed on a mechanical HDD: Northlight texture streaming & sector traversal stutter severely on HDDs. Move Control to an NVMe/SSD via Steam Storage settings if possible."
    }
    if ($Hw.IsUltrawide) {
        $warnings += "[i] Ultrawide display detected ($($Hw.ScreenWidth)x$($Hw.ScreenHeight), aspect $($Hw.AspectRatio)): Control v1.30+ supports 21:9 natively (m_fUltrawideMaxCameraNearReduction=0.75); 32:9 users can add PCGamingWiki aspect-ratio patches if HUD/pillarboxing bothers you."
    }
    if ($Hw.CpuName -match '13th Gen|14th Gen|Core\(TM\) Ultra') {
        $warnings += "[i] Intel 13th/14th Gen / Core Ultra CPU detected: Keep motherboard/laptop BIOS updated (0x12B+ microcode) to prevent voltage instability crashes, and use the P-Core launchers."
    }
    if (-not $Hw.WindowsHdrOn) {
        $warnings += "[i] Windows HDR is OFF (SDR panel): Force-disabled m_eAllowHDR=0 in renderer.ini to avoid SDR black-screen / washed-out bugs."
    }
    $recSteamCmd = Get-RecommendedSteamLaunchCommand -Hw $Hw -RecommendedApi $PresetMeta.RecommendedApi
    if ($Hw.IsHybridCpu) {
        $warnings += "[i] Hybrid CPU detected ($($Hw.CpuName)): Pin Control strictly to Performance cores (Mask $($Hw.PCoreMask) / 0x$([Convert]::ToString([int64]$Hw.PCoreMask, 16).ToUpper())) via Steam Launch Options ('$recSteamCmd') so your original Steam shortcut applies P-cores automatically without a second shortcut."
    }
    if ($SteamOpt.Found -and $SteamOpt.LaunchOptions -ne $recSteamCmd) {
        $warnings += "[!] Steam Launch Options currently: '$($SteamOpt.LaunchOptions)' -> Set to '$recSteamCmd' in Steam -> Control Properties -> General."
    }
    if ($SteamOpt.Found -and ($Hw.ActiveOverlays -contains 'NVIDIA Overlay (Alt+Z)') -and (-not $SteamOpt.SteamOverlayDisabled)) {
        $warnings += "[!] NVIDIA Overlay is running while Steam Overlay is still active: turn OFF 'Enable the Steam Overlay while in-game' in Steam Properties so only 1 overlay hooks CoherentGTCore.dll."
    }
    if ($Hw.NvDrs -and $Hw.NvDrs.Available) {
        if ($Hw.NvDrs.GlobalDlssOverride -and $Hw.NvDrs.ControlDlssOverride -ne 'OFF') {
            $warnings += "[!] NVIDIA App Global DLSS-SR Override is ON (Preset $($Hw.NvDrs.GlobalDlssPresetHex)): can cause bright/dark silhouette ringing halos around Jesse & rocks. Open NVIDIA App -> Graphics -> Control -> set 'DLSS Override - Model Presets' to 'Use the 3D application setting' (or Preset K)."
        }
        if ($Hw.NvDrs.ControlMaxFrameRate -eq 0 -and $PresetMeta.RecommendedApi -eq '-dx12') {
            $warnings += "[i] NVIDIA Control profile Max Frame Rate is uncapped: Cap at 60 FPS (for cool laptop temps / Alt+Z recording) or <= $($Hw.ScreenHz) FPS in NVIDIA App / Control Panel."
        }
    }
    if ($Hw.TdrDelaySec -lt 8) {
        $warnings += "[!] Windows GPU TDR Timeout is only $($Hw.TdrDelaySec)s: Run Script #3 ('3-Apply Windows Stability Tweaks (Admin).bat') to set TdrDelay=10s and prevent 0x887A0006 freezes in Anchor/Former/Ashtray Maze or recording."
    }
    if ($Hw.GameDvrEnabled) {
        $warnings += "[!] Xbox Game Bar / GameDVR Capture is ON: background capture hooks can collide with NVIDIA/Steam overlays and cause CoherentGTCore.dll (0xc0000005) crashes. Disable via Script #3 or Windows Gaming settings."
    }
    if ($Hw.AudioInjectorServices -and $Hw.AudioInjectorServices.Count -gt 0) {
        $warnings += "[!] Audio Injector Service(s) RUNNING ($($Hw.AudioInjectorServices -join ', ')): OEM Nahimic/Sonic Studio hooks can crash DX12/CoherentGTCore in long sessions. Script #3 can safely pause them while speakers continue working."
    }
    $badHooks = @($Hw.ActiveOverlays | Where-Object { $_ -ne 'NVIDIA Overlay (Alt+Z)' -and $_ -ne 'AMD Software Overlay' })
    if ($badHooks.Count -gt 0) {
        $warnings += "[i] Third-party hooks/overlays running ($($badHooks -join ', ')): Close extra overlays, RTSS, Razer Cortex, Overwolf, OBS hooks, and Wallpaper Engine during 1+ hour sessions."
    }
    if (-not $Hw.VcRuntimeOk) {
        $warnings += "[!] Missing VC++ x64 Runtime (vcruntime140_1.dll / vcruntime140.dll): Run VC_redist.x64.exe inside your Control folder to prevent CheckCDLL.dll launch crashes."
    }
    if ($Hw.PageFileMB -eq 0 -or ($Hw.PageFileMB -gt 0 -and $Hw.PageFileMB -lt 4096 -and $Hw.RamGB -le 18)) {
        $warnings += "[!] Low or disabled Windows Pagefile ($($Hw.PageFileMB) MB): Control DX12 long sessions can crash OOM. Set Virtual Memory -> 'Automatically manage paging file size for all drives'."
    }
    if ($Hw.OnBattery) {
        $warnings += "[!] Laptop appears to be running on BATTERY power: plug in your AC charger before playing Control for stable clocks, cool thermals, and zero stutter."
    }
    if ($Hw.SyncAdvice -and (-not $Hw.SyncAdvice.IsExact60Sync)) {
        $warnings += "[i] Monitor Refresh Sync ($($Hw.ScreenHz)Hz | Supported: $($Hw.SupportedHz -join ', ')Hz): $($Hw.SyncAdvice.Summary)"
        if ($Hw.ActiveOverlays -contains 'NVIDIA Overlay (Alt+Z)') {
            $warnings += "[i] NVIDIA Alt+Z Recording Tip: When capturing 60 FPS on a $($Hw.ScreenHz)Hz display, switch Windows Display Refresh to 60Hz or 120Hz (exact multiple of 60) and keep ShadowPlay Desktop Capture OFF unless recording the desktop to avoid minor Borderless capture hitches."
        }
    }
    $warnings += "[i] Type B Black Screen Tip (3D world black while HUD/white outlines stay visible): Press ESC -> Options -> Display -> toggle 'Volumetric Lighting' to flush the fog buffer immediately without restarting. Keep GPU clocks at stock."
    $warnings += "[i] Steam Community Tip: Wait 1-2 min at the Main Menu after GPU driver updates for shader warm-up; press Alt+Enter (or toggle Fullscreen/Borderless) if transient DX12 audio/traversal stutter loops appear; cap at 90-96 FPS if 144Hz+ camera panning feels rough; test Steam Overlay OFF even without NVIDIA Alt+Z if random combat crashes occur."
    $warnings += "[i] FPS Decay / Pause Stutter / Startup Crash Tip: If FPS drops to single digits until pausing (or loading freezes), try 'Control Pause Stutter Fix' (Nexus #166) & clear DX shader cache. For BEX64 / ucrtbase.dll (0xc0000409) startup crashes, run Steam 'Verify integrity of game files' and regenerate renderer.ini. On Steam Deck / Linux / Bazzite, add '-dx11' for Communications Dept. crashes."
    $warnings += "[i] Texture Pool Guard Tip: ControlTexturePoolGuard v1.3.0 sets MaxDroppedMipsPlayer=0, MaxDroppedMipsCharacters=0, MaxTexReqMs=2.0, and logs extra Northlight lighting/streaming tweakables (read-only). Set any key to -1 in ControlTexturePoolGuard.ini to restore stock; on 8 GB RAM or 6 GB RT-On GPUs, set MinPoolMB=1024 (or 1280) if paging hitches occur."
    if ($Hw.PowerPlanName -match 'Power saver') {
        $warnings += "[!] Windows Power Plan is set to '$($Hw.PowerPlanName)': Switch to 'Balanced' or 'High performance' on AC power to stop micro-stutters and TDR timeouts."
    }
    if ($Hw.Win11AutoHdrOn -and (-not $Hw.WindowsHdrOn)) {
        $warnings += "[i] Windows 11 Auto HDR setting is enabled globally while SDR is active: Control v1.30+ handles HDR natively via m_eAllowHDR."
    }
    if ($Hw.Win11OptWindowedGamesOn) {
        $warnings += "[i] Windows 11 'Optimizations for windowed games' is ON (SwapEffectUpgradeEnable != 0): if Control CTDs randomly on multi-GPU or RTX 30-50 systems, turn it OFF under Settings -> System -> Display -> Graphics (keep Borderless)."
    }
    if ($Hw.OneDriveDocsConflict) {
        $warnings += "[i] OneDrive sync overlaps Documents / Saved Games: Pause OneDrive syncing during long sessions if saves fail to write or stutter."
    }

    $backupShown = if ($BackupFile) { $BackupFile } else { 'Fresh install (no prior renderer.ini existed)' }
    $ovList = if ($Hw.ActiveOverlays -and $Hw.ActiveOverlays.Count -gt 0) { ($Hw.ActiveOverlays -join ', ') } else { 'None detected' }
    $audList = if ($Hw.AudioInjectorServices -and $Hw.AudioInjectorServices.Count -gt 0) { ($Hw.AudioInjectorServices -join ', ') } else { 'None Running' }

    $report = @"
CONTROL ULTIMATE EDITION - UNIVERSAL FIX DIAGNOSTIC REPORT
Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
====================================================================
GAME INSTALLATION:
  Path       : $InstallDir (Storage: $diskMedia)
  Store/Build: $($Build.StoreType) | $editionTag | FileVersion: $($Build.FileVersion) | v1.30+ Pipeline: $($Build.IsV130Plus)
  Backup File: $backupShown

SYSTEM HARDWARE:
  OS         : $($Hw.WindowsVersion) | Power Plan: $($Hw.PowerPlanName)
  CPU        : $($Hw.CpuName) ($($Hw.CpuCores)C / $($Hw.CpuThreads)T) | Hybrid P/E: $($Hw.IsHybridCpu) (P-Core Mask: $($Hw.PCoreMask))
  RAM / Page : $($Hw.RamGB) GB RAM | Pagefile: $($Hw.PageFileMB) MB | VC++ x64 OK: $($Hw.VcRuntimeOk)
  Display    : $($Hw.ScreenWidth)x$($Hw.ScreenHeight) @ $($Hw.ScreenHz)Hz (Supported Hz: $($Hw.SupportedHz -join ', ') | Aspect: $($Hw.AspectRatio), Ultrawide: $($Hw.IsUltrawide)) | HDR: $($Hw.WindowsHdrOn) (Win11 AutoHDR: $($Hw.Win11AutoHdrOn))
  Sync Guide : $($Hw.SyncAdvice.Summary)
  Hybrid MUX : $($Hw.IsHybridLaptop) | On Battery: $($Hw.OnBattery) | Windows HAGS: $($Hw.HagsEnabled) | OneDrive Sync Conflict: $($Hw.OneDriveDocsConflict)
GPUs:
$gpuLines

APPLIED PRESET:
  Profile    : $($PresetMeta.Name)
  Summary    : $($PresetMeta.Description)
  Steam Cmd  : $recSteamCmd

WINDOWS STABILITY STATUS:
  Control Flow Guard (DX12): $($Hw.CfgDx12State) (Recommended: False/Disabled)
  Control Flow Guard (DX11): $($Hw.CfgDx11State) (Recommended: False/Disabled)
  Windows MPO Disabled     : $($Hw.MpoDisabled) (OverlayTestMode=5 helps prevent 1b8 black screens)
  GPU TDR Timeout Guard    : $($Hw.TdrDelaySec)s (Recommended: 10s for heavy DX12 scenes & capture)
  Xbox Game Bar / GameDVR  : $(if ($Hw.GameDvrEnabled) { 'ON (Risk: disable for single-overlay safety)' } else { 'OFF (Safe)' })
  Win11 Opt. Windowed Games: $(if ($Hw.IsWin11) { if ($Hw.Win11OptWindowedGamesOn) { 'ON (Try OFF in Win11 Graphics if CTDs occur)' } else { 'OFF' } } else { 'N/A (Windows 10)' })
  Audio Injector Services  : $audList
  Steam Overlay Disabled   : $($SteamOpt.SteamOverlayDisabled)
  Active Overlay/Hook Procs: $ovList

WARNINGS & NEXT ACTIONS:
$($warnings -join "`r`n")

GPU OVERLAY, GAMEPLAY BUGS & SAVE SAFETY CHECKLIST:
  1. Single Original Steam Shortcut: Use Launch Options '$recSteamCmd' so your original Steam Desktop icon / Play button pins P-cores and skips the DX popup automatically (no second shortcut needed).
  2. Single Overlay & Recording Rule: Keep GameDVR OFF, Steam Overlay OFF when recording with NVIDIA Alt+Z, keep ShadowPlay Desktop Capture OFF during games, match Windows refresh to 60Hz/120Hz when recording 60 FPS, and close RTSS/Discord Overlays (prevents CoherentGTCore.dll 0xc0000005 crashes & minor capture hitches).
  3. GPU Driver Control Panel -> Control_DX12.exe / Control_DX11.exe:
     - Max Frame Rate: Cap <= monitor Hz (60 FPS recommended on laptops/recording; prevents >120 FPS Telekinesis Launch & ragdoll physics jitter).
     - Anisotropic Filtering: 16x | Shader Cache Size (Global): 10 GB or Unlimited | Power: Prefer Max Perf.
  4. Windows Defender & TDR Guard (Script #3): Set TdrDelay=10s + add Control folder to Defender Exclusions to prevent real-time .rmdp stalls and Anchor/Former/Mold-1/Ashtray Maze timeouts.
  5. Blank Map / Elevator / Boss / AWE Softlocks: Blank sector map -> Fast Travel at a Control Point & wait for sub-map load; stuck door/Tommasi/Salvador/Mold-1/AWE Hartman -> Fast Travel to another sector & back (respawns lost Fra Mauro power cores) or Mission Select from Main Menu; check both Eagle Limited & Fra Mauro wings for 'The Third Thing', avoid Alt-Tab during AWE triggers, and restart to menu if 'A Dark Place' intercom locks.
  6. Audio & Controller: Disable Steam Input if dialogue cursors/controllers lock up; use 24-bit 48000 Hz audio (stops missing voice/SFX desync & 192 kHz crackle); keep mouse polling <= 1000 Hz.
  7. Save & Progression Softlock Prevention: Before starting a New Game with prior saves, back up & clear Steam userdata\<id>\870780\remote (or Saved Games\Remedy\Control) so old sector data cannot pre-open doors. If Interact prompts vanish, reset Keybinds to Default.
  8. Steam Achievements: 100% SAFE (renderer.ini edits, %command% Launch Options, and P-core affinity do not disable achievements).
====================================================================
"@
    [System.IO.File]::WriteAllText($ReportPath, $report, (New-Object System.Text.UTF8Encoding($false)))
}

function Test-IsOurPoolGuardDll {
    param([string]$DllPath)
    if (-not (Test-Path -LiteralPath $DllPath)) { return $false }
    try {
        $bytes = [System.IO.File]::ReadAllBytes($DllPath)
        $text = [System.Text.Encoding]::ASCII.GetString($bytes)
        return $text.Contains('ControlTexturePoolGuard')
    } catch { return $false }
}

function Install-TexturePoolGuard {
    param([string]$InstallDir, [double]$RamGB = 16.0)
    $srcDir = Join-Path $PackageRoot 'optional\texture_pool_guard'
    $srcDll = Join-Path $srcDir 'iphlpapi.dll'
    $srcIni = Join-Path $srcDir 'ControlTexturePoolGuard.ini'
    if (-not $InstallDir -or -not (Test-Path -LiteralPath $srcDll)) { return $false }
    $dstDll = Join-Path $InstallDir 'iphlpapi.dll'
    $dstIni = Join-Path $InstallDir 'ControlTexturePoolGuard.ini'
    if ((Test-Path -LiteralPath $dstDll) -and (-not (Test-IsOurPoolGuardDll -DllPath $dstDll))) {
        Write-Host "[!] Existing third-party iphlpapi.dll detected in game folder; skipping Texture Pool Guard to avoid conflicts." -ForegroundColor Yellow
        return $false
    }
    Copy-Item -LiteralPath $srcDll -Destination $dstDll -Force
    if ((Test-Path -LiteralPath $srcIni) -and (-not (Test-Path -LiteralPath $dstIni))) {
        $iniText = Get-Content -LiteralPath $srcIni -Raw
        if ($RamGB -le 9.0) {
            $iniText = $iniText -replace 'MinPoolMB=-1', 'MinPoolMB=1024'
            Write-Host "  [i] <=9 GB system RAM detected: seeded MinPoolMB=1024 to prevent DX12 paging hitches." -ForegroundColor Gray
        }
        [System.IO.File]::WriteAllText($dstIni, $iniText, (New-Object System.Text.UTF8Encoding($false)))
    }
    return $true
}

function Remove-TexturePoolGuard {
    param([string]$InstallDir)
    if (-not $InstallDir) { return $false }
    $dstDll = Join-Path $InstallDir 'iphlpapi.dll'
    $removed = $false
    if (Test-IsOurPoolGuardDll -DllPath $dstDll) {
        Remove-Item -LiteralPath $dstDll -Force -ErrorAction SilentlyContinue
        $removed = $true
        foreach ($extra in @('ControlTexturePoolGuard.ini', 'ControlTexturePoolGuard.log', 'ControlTexturePoolGuard.prev.log')) {
            $ep = Join-Path $InstallDir $extra
            if (Test-Path -LiteralPath $ep) { Remove-Item -LiteralPath $ep -Force -ErrorAction SilentlyContinue }
        }
    }
    return $removed
}

function Invoke-Restore {
    param([string]$InstallDir)
    Write-Banner "Restore Original Control Settings"
    $origPkg = Join-Path $BackupRoot 'renderer.ini.original_backup.json'
    $origGame = if ($InstallDir) { Join-Path $InstallDir '_control_fixes_backups\renderer.ini.original_backup.json' } else { '' }
    $src = if (Test-Path $origPkg) { $origPkg } elseif ($origGame -and (Test-Path $origGame)) { $origGame } else { $null }

    if ($src -and $InstallDir) {
        Copy-Item $src (Join-Path $InstallDir 'renderer.ini') -Force
        Write-Host "[OK] Restored original renderer.ini to $InstallDir" -ForegroundColor Green
    } else {
        Write-Host "[!] No original renderer.ini backup found." -ForegroundColor Yellow
    }

    if (Remove-TexturePoolGuard -InstallDir $InstallDir) {
        Write-Host "[OK] Removed ControlTexturePoolGuard (iphlpapi.dll + INI/log)." -ForegroundColor Green
    }
    if ($InstallDir -and (Test-Path -LiteralPath (Join-Path $InstallDir 'plugins\ControlWalkman.asi'))) {
        Write-Host "[i] Optional FBC Walkman (plugins\ControlWalkman.asi) & your Music\ folder were left untouched." -ForegroundColor Gray
    }

    Restore-WindowsGpuPreference
    $removedLnks = Remove-DuplicateDesktopShortcuts
    foreach ($r in $removedLnks) { Write-Host "[OK] Removed extra desktop shortcut: $r" -ForegroundColor Green }

    $st = Get-SteamLaunchOptionStatus
    if ($st.Found -and (-not $st.SteamRunning)) {
        if (Set-SteamLocalConfigLaunch -VdfPaths $st.VdfPaths -LaunchOptionsVal '' -DisableOverlay:$false -RestoreMode:$true) {
            Write-Host "[OK] Cleared toolkit Steam Launch Options / Overlay override in localconfig.vdf." -ForegroundColor Green
        }
    } elseif ($st.Found -and $st.SteamRunning -and $st.LaunchOptions -match 'affinity') {
        Write-Host "[i] Clear Steam Launch Options in Steam -> Control Properties -> General if you want defaults." -ForegroundColor Yellow
    }
    Write-Host ""
    Write-Host "If you also applied Windows CFG / MPO tweaks via script #3, run script #3 and choose Restore." -ForegroundColor Cyan
}

function Configure-OptionalWalkman {
    param(
        [string]$InstallDir,
        [ValidateSet('Prompt', 'On', 'Off', 'Skip')]
        [string]$RequestedMode = 'Prompt'
    )
    $result = [PSCustomObject]@{ Configured = $false; Enabled = $false; AsiPresent = $false; StatusText = 'Unchanged' }
    if (-not $InstallDir -or $RequestedMode -eq 'Skip') { return $result }

    $walkmanUrl = 'https://github.com/abhiramraj5/control-fbc-walkman-astral-tape-deck/releases/latest'
    $iniPath = Join-Path $InstallDir 'ControlTexturePoolGuard.ini'
    $asiPath = Join-Path $InstallDir 'plugins\ControlWalkman.asi'
    $musicDir = Join-Path $InstallDir 'plugins\ControlWalkman\Music\My_Playlist'
    $asiPresent = Test-Path -LiteralPath $asiPath
    $result.AsiPresent = $asiPresent

    if (-not (Test-Path -LiteralPath $iniPath)) {
        if ($RequestedMode -eq 'Prompt') {
            Write-Host ""
            Write-Host "Optional Companion Mod: FBC Walkman - Astral Tape Deck" -ForegroundColor Cyan
            Write-Host "  (Requires ControlTexturePoolGuard iphlpapi.dll to be installed on DX12 first.)" -ForegroundColor Gray
            Write-Host "  Download / Info: $walkmanUrl" -ForegroundColor Gray
        }
        $result.StatusText = 'PoolGuard INI not present (DX11 or skipped)'
        return $result
    }

    $curText = Get-Content -LiteralPath $iniPath -Raw
    $currentlyOn = ($curText -match '(?m)^\s*LoadWalkmanPlugin\s*=\s*1\b')
    $wantEnable = $currentlyOn

    if ($RequestedMode -eq 'On') {
        $wantEnable = $true
    } elseif ($RequestedMode -eq 'Off') {
        $wantEnable = $false
    } else {
        Write-Host ""
        Write-Host "Optional Custom Music Player: FBC Walkman - Astral Tape Deck (v0.7.1)" -ForegroundColor Cyan
        Write-Host "  - Exclusive to SHUM 1 + SHUM 2 (all arcade modes EXCEPT Ashtray Maze) & Jukebox (Expeditions)" -ForegroundColor Gray
        Write-Host "  - Walk within 5m -> live PUT_ON headphone anim -> single-playlist Ordered Queue (#1->#2->#3, NO shuffle)" -ForegroundColor Gray
        Write-Host "  - Click-to-type Search bar (scales to 1000s of songs) | Edit queue in ESC Pause | [X] / end triggers TAKE_OFF" -ForegroundColor Gray
        Write-Host "  - 3.0s SHUM intro wait + 1.5s fade-in, 1.2s fade-out, Quiet / Balanced* / Loud SFX-safe presets" -ForegroundColor Gray
        Write-Host "  - 100% optional, outer free-roam silent (no 'H' key), zero copyrighted audio, Steam Achievements safe" -ForegroundColor Gray
        Write-Host "  - Current status: LoadWalkmanPlugin=$(if ($currentlyOn) { '1 (ON)' } else { '0 (OFF)' }) | Plugin DLL: $(if ($asiPresent) { 'Installed' } else { 'Not installed yet' })" -ForegroundColor Gray
        Write-Host ""
        Write-Host "  [1] Keep OFF (Default - Vanilla Game Music Only)" -ForegroundColor White
        Write-Host "  [2] Enable FBC Walkman: Astral Tape Deck (LoadWalkmanPlugin=1)" -ForegroundColor White
        if (-not $asiPresent) {
            Write-Host "  [O] Open Official Download Page on GitHub (separate MIT mod, no silent download)" -ForegroundColor White
        }
        $wAns = Read-Host "  Choose option (Enter = $(if ($currentlyOn) { '2' } else { '1' }))"
        if ([string]::IsNullOrWhiteSpace($wAns)) {
            $wantEnable = $currentlyOn
        } elseif ($wAns -match '^[Oo]') {
            try { Start-Process $walkmanUrl } catch {}
            Write-Host "  [OK] Opened $walkmanUrl" -ForegroundColor Green
            Write-Host "  Extract plugins\ControlWalkman.asi into your Control folder, then re-run Option [5] to enable." -ForegroundColor Gray
            $result.StatusText = 'Opened official GitHub release page'
            return $result
        } else {
            $wantEnable = ($wAns -eq '2')
        }
    }

    if ($wantEnable -and (-not $asiPresent) -and $RequestedMode -eq 'Prompt') {
        Write-Host ""
        Write-Host "  [!] ControlWalkman.asi is not in plugins\ yet (this Fix Pack keeps audio plugins separate)." -ForegroundColor Yellow
        Write-Host "      1. Download FBC_Walkman_Astral_Tape_Deck_v0.7.1.zip from:" -ForegroundColor Gray
        Write-Host "         $walkmanUrl" -ForegroundColor White
        Write-Host "      2. Extract its plugins\ folder into: $InstallDir" -ForegroundColor Gray
        Write-Host "      3. Drop your own .mp3/.flac/.wav/.ogg/.m4a songs into: $musicDir" -ForegroundColor Gray
        $openAns = Read-Host "      Open the official GitHub Releases page now? [Y/N]"
        if ($openAns -match '^[Yy]') {
            try { Start-Process $walkmanUrl } catch {}
        }
        New-Item -ItemType Directory -Force -Path $musicDir | Out-Null
        $wantEnable = $false
        $result.StatusText = 'OFF safely until ControlWalkman.asi is extracted (Music folder ready)'
    } else {
        $result.StatusText = if ($wantEnable) { 'ON (LoadWalkmanPlugin=1)' } else { 'OFF (Vanilla game music)' }
    }

    $targetVal = if ($wantEnable) { '1' } else { '0' }
    if ($curText -match '(?m)^\s*LoadWalkmanPlugin\s*=\s*\d+') {
        $newText = [regex]::Replace($curText, '(?m)^\s*LoadWalkmanPlugin\s*=\s*\d+', "LoadWalkmanPlugin=$targetVal")
    } else {
        $newText = $curText.TrimEnd() + "`r`nLoadWalkmanPlugin=$targetVal`r`n"
    }
    [System.IO.File]::WriteAllText($iniPath, $newText, (New-Object System.Text.UTF8Encoding($false)))
    if ($wantEnable) {
        New-Item -ItemType Directory -Force -Path $musicDir | Out-Null
        Write-Host "  [OK] Enabled FBC Walkman (LoadWalkmanPlugin=1). Songs folder: $musicDir" -ForegroundColor Green
    } else {
        Write-Host "  [OK] FBC Walkman set to OFF (LoadWalkmanPlugin=0 — vanilla game music only)." -ForegroundColor Gray
    }
    $result.Configured = $true
    $result.Enabled = $wantEnable
    return $result
}

function Invoke-CleanForPublicShare {
    Write-Banner "Clean Personal Logs & Backups Before Sharing"
    Write-Host "This removes only personal generated files inside $PackageFolderName\:" -ForegroundColor Yellow
    Write-Host "  - backups\ , launchers\ , DIAGNOSTIC_REPORT.txt"
    Write-Host "(Your active game folder renderer.ini and _control_fixes_backups\ stay untouched.)" -ForegroundColor Gray
    $ans = Read-Host "`nProceed with cleaning for public ZIP / GitHub sharing? [Y/N]"
    if ($ans -match '^[Yy]') {
        if (Test-Path $BackupRoot) { Remove-Item $BackupRoot -Recurse -Force }
        if (Test-Path $LaunchersDir) { Remove-Item $LaunchersDir -Recurse -Force }
        if (Test-Path $ReportPath) { Remove-Item $ReportPath -Force }
        Write-Host "[OK] Cleaned! $PackageFolderName\ is now ready to zip or push publicly." -ForegroundColor Green
    }
}

# --- MAIN EXECUTION ---
$hw = Get-HardwareProfile
$autoDir = Find-ControlInstallPath -PreferredPath $GamePath

if ($Mode -eq 'Menu') {
    Write-Banner "Control Ultimate Edition - Universal 1-Click Fix Pack"
    Write-Host "Runs under YOUR permissions only (asks before editing any folder; Admin UAC only if requested)." -ForegroundColor Gray
    Write-Host ""
    Write-Host "  [1] Configure / Fix Control Game Settings (Asks Game Folder First)" -ForegroundColor White
    Write-Host "  [2] Apply Windows Stability Tweaks Only (CFG Off + Optional MPO Fix - Admin UAC)"
    Write-Host "  [3] Restore Original Settings (Uninstall)"
    Write-Host "  [4] Clean Personal Backups/Reports Before Sharing Publicly"
    Write-Host "  [5] Configure Optional Custom Music Player (FBC Walkman: Astral Tape Deck)"
    Write-Host "  [0] Exit"
    $topChoice = Read-Host "`nSelect an option [1-5, 0]"
    switch ($topChoice) {
        '2' {
            $adminScript = Join-Path $ScriptRoot 'Apply-WindowsTweaks.ps1'
            $curSid = ''
            try { $curSid = ([Security.Principal.WindowsIdentity]::GetCurrent()).User.Value } catch {}
            $aArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$adminScript`""
            if ($autoDir) { $aArgs += " -InstallDir `"$autoDir`"" }
            if ($curSid) { $aArgs += " -UserSid `"$curSid`"" }
            Start-Process powershell -Verb RunAs -ArgumentList $aArgs
            exit 0
        }
        '3' {
            $installDir = Select-ControlInstallPathInteractive -AutoDetectedPath $autoDir
            Invoke-Restore -InstallDir $installDir
            if (-not $NoPause) { Read-Host "Press Enter to exit" }
            exit 0
        }
        '4' {
            Invoke-CleanForPublicShare
            if (-not $NoPause) { Read-Host "Press Enter to exit" }
            exit 0
        }
        '5' {
            $installDir = Select-ControlInstallPathInteractive -AutoDetectedPath $autoDir
            [void](Configure-OptionalWalkman -InstallDir $installDir -RequestedMode 'Prompt')
            if (-not $NoPause) { Read-Host "Press Enter to exit" }
            exit 0
        }
        '0' { exit 0 }
    }
    $installDir = Select-ControlInstallPathInteractive -AutoDetectedPath $autoDir
} else {
    $installDir = $autoDir
    if (-not $installDir) {
        Write-Host "Could not auto-detect Control installation folder." -ForegroundColor Yellow
        $installDir = Select-ControlInstallPathInteractive -AutoDetectedPath $null
    }
}

$build = Get-ControlBuildInfo -InstallDir $installDir
$steamOpt = Get-SteamLaunchOptionStatus

if ($Mode -eq 'Restore') {
    Invoke-Restore -InstallDir $installDir
    if (-not $NoPause) { Read-Host "Press Enter to exit" }
    exit 0
}

if ($Mode -eq 'Walkman') {
    [void](Configure-OptionalWalkman -InstallDir $installDir -RequestedMode $WalkmanMode)
    if (-not $NoPause) { Read-Host "Press Enter to exit" }
    exit 0
}

if ($Mode -eq 'Launchers') {
    New-OptimizedLaunchers -InstallDir $installDir -Hw $hw -DesktopShortcuts:$CreateDesktopShortcuts
    Write-Host "[OK] Created optimized launchers." -ForegroundColor Green
    if (-not $NoPause) { Read-Host "Press Enter to exit" }
    exit 0
}

$chosenPreset = $Preset
if ($Mode -eq 'Menu') {
    $autoName = Get-RecommendedPresetName -Hw $hw
    $autoMeta = Get-PresetMeta -PresetName $autoName -Hw $hw
    $isRtxGpu = ($hw.PrimaryGpu -and $hw.PrimaryGpu.IsRtx)
    $vramVal = if ($hw.PrimaryGpu) { $hw.PrimaryGpu.VramGB } else { 4.0 }
    $gpuDisplay = if ($hw.PrimaryGpu) { "$($hw.PrimaryGpu.Name) ($($hw.PrimaryGpu.VramGB) GB VRAM)" } else { "Unknown GPU" }

    Write-Banner "Step 2: Hardware Audit & Goal Selection"
    Write-Host "Game Folder    : $installDir ($($build.StoreType), Build $($build.FileVersion))" -ForegroundColor Gray
    Write-Host "CPU            : $($hw.CpuName) ($($hw.CpuCores)C/$($hw.CpuThreads)T, Hybrid P/E: $($hw.IsHybridCpu))" -ForegroundColor Gray
    Write-Host "GPU & VRAM     : $gpuDisplay" -ForegroundColor Gray
    Write-Host "Display / HDR  : $($hw.ScreenWidth)x$($hw.ScreenHeight) @ $($hw.ScreenHz)Hz (Supported: $($hw.SupportedHz -join ', ')Hz) | Windows HDR: $($hw.WindowsHdrOn)" -ForegroundColor Gray
    Write-Host "Refresh Sync   : $($hw.SyncAdvice.Summary)" -ForegroundColor $(if ($hw.SyncAdvice.IsExact60Sync) { 'Green' } else { 'Yellow' })
    if ($hw.OnBattery) { Write-Host "Power Status   : [!] ON BATTERY - Plug in AC charger for stable 60 FPS!" -ForegroundColor Yellow }
    Write-Host "Recommended    : $($autoMeta.Description)" -ForegroundColor Green
    Write-Host ""
    Write-Host "Choose your priority:" -ForegroundColor Cyan
    Write-Host "  [1] Smooth Playback & Max FPS - Recommended for Laptops / Overlay Recording / Stutter-Free" -ForegroundColor White
    Write-Host "      (Non-blurry Medium/High Textures + Low Heavy Shaders + RT Off)" -ForegroundColor Gray
    Write-Host "  [2] Pure DX11 Frame-Pacing Mode (-dx11, Zero DX12 Texture Bug, Best for Non-RTX / Min-Spec)" -ForegroundColor White
    Write-Host "  [3] Balanced Visuals & Clarity (Medium/High Mixed Settings)" -ForegroundColor White
    Write-Host "  [4] High / Ultra + Optional Ray Tracing (For 8GB+ GPUs: RTX 3060-5090 / RX 6800+)" -ForegroundColor White
    Write-Host "  [5] Choose Any Exact Preset Manually" -ForegroundColor White
    $choice = Read-Host "`nSelect [1-5] (Enter = 1)"
    if ([string]::IsNullOrWhiteSpace($choice)) { $choice = '1' }
    switch ($choice) {
        '1' {
            if ($isRtxGpu -and $vramVal -ge 4.5) {
                Write-Host "`nYour RTX GPU supports DLSS (DX12) or native DX11:" -ForegroundColor Cyan
                Write-Host "  [1] DX12 + DLSS Quality (Recommended: higher FPS headroom, sharper edges, cooler GPU)"
                Write-Host "  [2] DX11 Native Smoothness (Zero DX12 texture bug, steadiest native frame pacing)"
                $apiPick = Read-Host "Pick API [1-2] (Enter = 1)"
                $chosenPreset = if ($apiPick -eq '2') { 'SmoothPerf_DX11' } else { 'SmoothPerf_DX12' }
            } else {
                $chosenPreset = if ($vramVal -lt 4.5) { 'MinSpec4GB_DX11' } else { 'SmoothPerf_DX11' }
            }
            $CreateDesktopShortcuts = ($build.StoreType -ne 'Steam')
        }
        '2' { $chosenPreset = if ($vramVal -lt 4.5) { 'MinSpec4GB_DX11' } else { 'SmoothPerf_DX11' }; $CreateDesktopShortcuts = ($build.StoreType -ne 'Steam') }
        '3' { $chosenPreset = if ($vramVal -ge 7.5) { 'High8GB_DX12' } elseif ($isRtxGpu) { 'Balanced6GB_DX12' } else { 'VanillaSafe6GB_DX11' }; $CreateDesktopShortcuts = ($build.StoreType -ne 'Steam') }
        '4' {
            $chosenPreset = if ($isRtxGpu) { 'HighRT8GB_DX12' } else { 'High8GB_DX12' }
            if ($hw.PrimaryGpu -and $hw.PrimaryGpu.Name -match 'RTX\s*50\d{2}') {
                Write-Host "[!] Note: RTX 50-series Blackwell GPUs can hit DX12 Ray Tracing freezes on certain drivers (Opaque-only selected; use SmoothPerf_DX12 or -dx11 if crashes occur)." -ForegroundColor Yellow
            }
            $CreateDesktopShortcuts = ($build.StoreType -ne 'Steam')
        }
        '5' {
            Write-Host "`nAll Presets:" -ForegroundColor Cyan
            Write-Host "  1) SmoothPerf_DX12     - Smooth 60 FPS Best Visuals (DX12 + 83% DLSS Anti-Fizzle, Ultra LOD, High Shadows, SpotLights/Foliage ON)"
            Write-Host "  2) SmoothPerf_DX11     - Pure Frame-Pacing Smoothness (DX11 Native, Zero Texture/DLSS Ringing Bug)"
            Write-Host "  3) MinSpec4GB_DX11     - 3-4GB GPUs (GTX 780 / 1050 Ti / 1650 / R9 280X)"
            Write-Host "  4) Balanced6GB_DX12    - 6GB GPUs (RTX 2060 / 3050 6GB) Balanced Clarity"
            Write-Host "  5) VanillaSafe6GB_DX11 - 6GB Pure DX11 High Textures"
            Write-Host "  6) High8GB_DX12        - 8GB+ GPUs High Raster (1080p/1440p/4K)"
            Write-Host "  7) HighRT8GB_DX12      - 8GB+ RTX Opaque Ray Tracing + DLSS Quality"
            Write-Host "  8) NativeDLAA_DX12     - 100% Native DLAA Clarity (Zero Upscaling Ghosting, 8GB+ or 60 FPS Cap)"
            $pSel = Read-Host "Pick preset [1-8]"
            $chosenPreset = switch ($pSel) {
                '1' { 'SmoothPerf_DX12' }
                '2' { 'SmoothPerf_DX11' }
                '3' { 'MinSpec4GB_DX11' }
                '4' { 'Balanced6GB_DX12' }
                '5' { 'VanillaSafe6GB_DX11' }
                '6' { 'High8GB_DX12' }
                '7' { 'HighRT8GB_DX12' }
                '8' { 'NativeDLAA_DX12' }
                default { $autoName }
            }
            $CreateDesktopShortcuts = ($build.StoreType -ne 'Steam')
        }
        default { $chosenPreset = $autoName; $CreateDesktopShortcuts = ($build.StoreType -ne 'Steam') }
    }
} elseif ($chosenPreset -eq 'Auto') {
    $chosenPreset = Get-RecommendedPresetName -Hw $hw
}

$meta = Get-PresetMeta -PresetName $chosenPreset -Hw $hw
$backupFile = Backup-RendererIni -InstallDir $installDir
$updatedIni = Update-RendererIni -InstallDir $installDir -Updates $meta.Settings
$removedLsao = Clear-StaleLsaoCache -InstallDir $installDir -RenderW $meta.Settings.m_iRenderResolutionX -RenderH $meta.Settings.m_iRenderResolutionY
$gpuBound = @()
if ($hw.IsHybridLaptop) {
    $gpuBound = Set-WindowsHighPerfGpuPreference -InstallDir $installDir
}

$poolGuardInstalled = $false
$poolGuardSrc = Join-Path $PackageRoot 'optional\texture_pool_guard\iphlpapi.dll'
if ($meta.RecommendedApi -eq '-dx12' -and (Test-Path -LiteralPath $poolGuardSrc)) {
    if ($Mode -eq 'Menu') {
        Write-Host ""
        Write-Host "DX12 Texture Pool Guard (Zero-ReShade Fix for Blurry Fast-Travel / Puzzle Textures):" -ForegroundColor Cyan
        Write-Host "  Prevents Control's DX12 renderer from collapsing its texture pool to ~100 MB (clay textures)" -ForegroundColor Gray
        Write-Host "  by auto-holding a safe VRAM floor (4GB->1024, 6GB->1536, 8GB->2048, 12GB+->3072 MB) via iphlpapi.dll." -ForegroundColor Gray
        $pgAns = Read-Host "  Install DX12 Texture Pool Guard (recommended)? [Y/N] (Enter = Y)"
        if ([string]::IsNullOrWhiteSpace($pgAns) -or $pgAns -match '^[Yy]') {
            $poolGuardInstalled = Install-TexturePoolGuard -InstallDir $installDir -RamGB $hw.RamGB
        }
    } else {
        $poolGuardInstalled = Install-TexturePoolGuard -InstallDir $installDir -RamGB $hw.RamGB
    }
}

$walkmanResult = $null
if ($poolGuardInstalled -and ($Mode -eq 'Menu' -or $WalkmanMode -ne 'Prompt')) {
    $walkmanResult = Configure-OptionalWalkman -InstallDir $installDir -RequestedMode $WalkmanMode
}

$removedShortcuts = @()
if ($build.StoreType -ne 'Steam' -or $CreateDesktopShortcuts) {
    New-OptimizedLaunchers -InstallDir $installDir -Hw $hw -DesktopShortcuts:$CreateDesktopShortcuts
} else {
    $removedShortcuts = Remove-DuplicateDesktopShortcuts
}

$recSteamCmd = Get-RecommendedSteamLaunchCommand -Hw $hw -RecommendedApi $meta.RecommendedApi
$steamSynced = $false
$copiedClipboard = $false
$hasNvOverlay = ($hw.ActiveOverlays -contains 'NVIDIA Overlay (Alt+Z)')

if ($build.StoreType -eq 'Steam' -and $steamOpt.Found) {
    try { Set-Clipboard -Value $recSteamCmd -ErrorAction Stop; $copiedClipboard = $true } catch {}
    if (-not $steamOpt.SteamRunning) {
        $steamSynced = Set-SteamLocalConfigLaunch -VdfPaths $steamOpt.VdfPaths -LaunchOptionsVal $recSteamCmd -DisableOverlay:$hasNvOverlay -RestoreMode:$false
        if ($steamSynced) { $steamOpt = Get-SteamLaunchOptionStatus }
    } elseif ($Mode -eq 'Menu' -and ($steamOpt.LaunchOptions -ne $recSteamCmd -or ($hasNvOverlay -and -not $steamOpt.SteamOverlayDisabled))) {
        Write-Host ""
        Write-Host "Steam Launch Integration (Uses YOUR Original Steam Shortcut - No Extra Shortcuts!):" -ForegroundColor Cyan
        Write-Host "  Target Launch Options : $recSteamCmd" -ForegroundColor White
        $syncAns = Read-Host "  Automatically restart Steam briefly to apply this directly (backup saved)? [Y/N]"
        if ($syncAns -match '^[Yy]' -and $steamOpt.SteamExe -and (Test-Path $steamOpt.SteamExe)) {
            Write-Host "Closing Steam gracefully..." -ForegroundColor Gray
            Start-Process $steamOpt.SteamExe -ArgumentList '-shutdown'
            $waitEnd = (Get-Date).AddSeconds(20)
            while ((Get-Date) -lt $waitEnd -and ($null -ne (Get-Process steam -ErrorAction SilentlyContinue))) { Start-Sleep -Milliseconds 500 }
            if ($null -eq (Get-Process steam -ErrorAction SilentlyContinue)) {
                $steamSynced = Set-SteamLocalConfigLaunch -VdfPaths $steamOpt.VdfPaths -LaunchOptionsVal $recSteamCmd -DisableOverlay:$hasNvOverlay -RestoreMode:$false
                Start-Process $steamOpt.SteamExe
                $steamOpt = Get-SteamLaunchOptionStatus
            } else {
                Write-Host "[!] Steam did not exit within 20s; left Clipboard ready instead." -ForegroundColor Yellow
            }
        }
    }
}

Write-DiagnosticReport -Hw $hw -InstallDir $installDir -Build $build -SteamOpt $steamOpt -PresetMeta $meta -BackupFile $backupFile

Write-Banner "Fixes Applied Successfully"
Write-Host "Preset Applied : $($meta.Description)" -ForegroundColor Green
Write-Host "Updated Config : $updatedIni" -ForegroundColor White
if ($backupFile) { Write-Host "Backup Saved   : $backupFile" -ForegroundColor Gray }
if ($removedLsao -and $removedLsao.Count -gt 0) {
    Write-Host "Cleaned LSAO   : Removed stale cache(s) $($removedLsao -join ', ')" -ForegroundColor Gray
}
if ($removedShortcuts -and $removedShortcuts.Count -gt 0) {
    Write-Host "Cleaned Icons  : Removed duplicate Desktop shortcut(s) ($($removedShortcuts -join ', '))" -ForegroundColor Gray
}
if ($gpuBound -and $gpuBound.Count -gt 0) {
    Write-Host "High-Perf GPU  : Bound $($gpuBound -join ', ') strictly to discrete GPU (GpuPreference=2)" -ForegroundColor Gray
}
if ($poolGuardInstalled) {
    Write-Host "Texture Guard  : Installed ControlTexturePoolGuard v1.3.0 (iphlpapi.dll + .ini; Northlight clarity tweaks + telemetry + opt-in Walkman loader)" -ForegroundColor Green
}
if ($walkmanResult -and $walkmanResult.StatusText -ne 'Unchanged') {
    Write-Host "Music Player   : FBC Walkman - $($walkmanResult.StatusText)" -ForegroundColor Cyan
}
if ($hw.SyncAdvice) {
    $syncColor = if ($hw.SyncAdvice.IsExact60Sync) { 'Green' } else { 'Yellow' }
    Write-Host "Refresh Sync   : $($hw.SyncAdvice.Summary)" -ForegroundColor $syncColor
}
if ($hw.OnBattery) {
    Write-Host "[!] AC POWER   : Laptop is on BATTERY - plug in charger for smooth 60 FPS!" -ForegroundColor Yellow
}
if ($build.StoreType -ne 'Steam' -or $CreateDesktopShortcuts) {
    Write-Host "Launchers Ready: $LaunchersDir" -ForegroundColor Gray
}
Write-Host "Full Report    : $ReportPath" -ForegroundColor Cyan
Write-Host ""
if ($build.StoreType -eq 'Steam') {
    if ($steamSynced) {
        Write-Host "[OK] ORIGINAL STEAM SHORTCUT UPDATED AUTOMATICALLY!" -ForegroundColor Green
        Write-Host "  Simply launch from Steam Play or your original 'Control Ultimate Edition' Desktop icon." -ForegroundColor White
        Write-Host "  Applied Launch Options: $recSteamCmd" -ForegroundColor Gray
    } else {
        Write-Host "IMPORTANT STEAM SETTING (Applies P-Cores + $($meta.RecommendedApi) via YOUR Original Steam Shortcut):" -ForegroundColor Yellow
        Write-Host "  In Steam -> Right-click Control -> Properties -> General -> Launch Options," -ForegroundColor Yellow
        Write-Host "  paste this exact line:" -ForegroundColor Yellow
        Write-Host "    $recSteamCmd" -ForegroundColor White
        Write-Host "  (What this does: runs Steam's original %command% with $($meta.RecommendedApi) and locks your CPU's Performance cores automatically - zero extra EXEs or shortcuts!)" -ForegroundColor Gray
        if ($copiedClipboard) { Write-Host "  [Copied to your Windows Clipboard automatically - just press Ctrl+V!]" -ForegroundColor Green }
        Write-Host "  (Current Steam Launch Options: '$($steamOpt.LaunchOptions)')" -ForegroundColor Gray
    }
    if ($hasNvOverlay -and -not $steamOpt.SteamOverlayDisabled) {
        Write-Host "  Also toggle OFF 'Enable the Steam Overlay while in-game' right above Launch Options (NVIDIA Overlay is active)." -ForegroundColor Yellow
    }
}
if ($hw.NvDrs -and $hw.NvDrs.Available -and $hw.NvDrs.GlobalDlssOverride -and $hw.NvDrs.ControlDlssOverride -ne 'OFF') {
    Write-Host ""
    Write-Host "IMPORTANT NVIDIA APP NOTICE (ANTI-AURA / ANTI-HALO):" -ForegroundColor Yellow
    Write-Host "  Your NVIDIA Global Base Profile forces DLSS Override ($($hw.NvDrs.GlobalDlssPresetHex))." -ForegroundColor Yellow
    Write-Host "  In NVIDIA App -> Graphics -> Control -> DLSS Override - Model Presets," -ForegroundColor White
    Write-Host "  set it to 'Use the 3D application setting' (or Preset K) to stop white/black edge halos!" -ForegroundColor White
}
if ($hw.TdrDelaySec -lt 8 -or $hw.GameDvrEnabled -or ($hw.AudioInjectorServices -and $hw.AudioInjectorServices.Count -gt 0)) {
    Write-Host ""
    Write-Host "LONG-SESSION STABILITY WARNINGS:" -ForegroundColor Yellow
    if ($hw.TdrDelaySec -lt 8) { Write-Host "  - GPU TDR timeout is $($hw.TdrDelaySec)s (recommend 10s via Script #3 to prevent 0x887A0006 resets)" -ForegroundColor Yellow }
    if ($hw.GameDvrEnabled) { Write-Host "  - Xbox Game Bar / GameDVR is ON (disable via Script #3 to avoid CoherentGTCore.dll crashes)" -ForegroundColor Yellow }
    if ($hw.AudioInjectorServices -and $hw.AudioInjectorServices.Count -gt 0) { Write-Host "  - Audio injector service(s) RUNNING: $($hw.AudioInjectorServices -join ', ') (optional reversible pause in Script #3)" -ForegroundColor Yellow }
}
if ($Mode -eq 'Menu') {
    $runWin = Read-Host "`nAlso apply Windows Stability Tweaks (CFG Off, MPO, 10s TDR, GameDVR Off, Defender)? (Admin UAC) [Y/N]"
    if ($runWin -match '^[Yy]') {
        $adminScript = Join-Path $ScriptRoot 'Apply-WindowsTweaks.ps1'
        $curSid = ''
        try { $curSid = ([Security.Principal.WindowsIdentity]::GetCurrent()).User.Value } catch {}
        $aArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$adminScript`" -InstallDir `"$installDir`""
        if ($curSid) { $aArgs += " -UserSid `"$curSid`"" }
        Start-Process powershell -Verb RunAs -ArgumentList $aArgs
    }
}
if (-not $NoPause) { Read-Host "`nPress Enter to close" }
