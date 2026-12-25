# Control & Control Ultimate Edition — Universal 1-Click Fix Pack

![Latest Release](https://img.shields.io/badge/release-v2.3.0-2ea44f)
![PoolGuard](https://img.shields.io/badge/ControlTexturePoolGuard-v1.3.0-0969da)
![Platform](https://img.shields.io/badge/Windows-10%20%2F%2011%20(x64)-0078d4)
![Stores](https://img.shields.io/badge/Stores-Steam%20%7C%20Epic%20%7C%20GOG-555555)
![License](https://img.shields.io/badge/license-MIT-blue)

**Author:** `razzprime23` | **Download:** [**Latest Release (`v2.3.0`)**](https://github.com/abhiramraj5/control_mod_fixes_everything/releases/latest) | **License:** [MIT](LICENSE.txt)

A safe, reversible, hardware-aware optimization and stability toolkit for **Control** and **Control Ultimate Edition** (Steam, Epic Games, and GOG — tested through **Update v1.30+ / Build `0.0.518.2177`**).

Engineered to resolve **black screens (`LiveKernelEvent 1b8` & volumetric `NaN` blackouts)**, **blurry/muddy fast-travel textures**, **TAA/DLSS ghosting & hair fizzle**, **DX12 Control Flow Guard micro-stutters**, **Intel hybrid CPU E-core crashes**, and **overlay/audio injector conflicts (`CoherentGTCore.dll`)** across all PC hardware tiers — from official **Minimum Spec PCs (3–4 GB VRAM / GTX 780 / R9 280X)** to **6 GB mid-range GPUs** and **8 GB+ RTX/Radeon/Arc desktops & laptops**.

---

## Compatibility, Safety & Antivirus Transparency

* **Supported Editions:** *Control* & *Control Ultimate Edition* on **Steam** (AppID `870780`), **Epic Games**, and **GOG** (Windows 10/11 64-bit; tested through Update `v1.30+` / Build `0.0.518.2177`).
* **Zero Game Binary Tampering:** Never patches or overwrites `Control.exe`, `Control_DX11.exe`, `Control_DX12.exe`, shaders, or `.rmdp` packfiles.
* **Single Original Steam Shortcut:** Uses your existing *Control Ultimate Edition* Steam Play button / Desktop shortcut only — zero duplicate shortcuts or wrapper `.exe` files.
* **100% Steam Achievements Safe & Fully Reversible:** Permanent backups are stored inside `backups\` and `<GameFolder>\_control_fixes_backups\`, and **`2-Restore Original Settings.bat`** reverts everything cleanly.
* **Open-Source `iphlpapi.dll` Notice:** The **optional** DX12 `ControlTexturePoolGuard v1.3.0` proxy DLL (`optional\texture_pool_guard\iphlpapi.dll`, hardened with `-fvisibility=hidden -s --build-id=none -ffile-prefix-map`) uses standard DLL forwarding + exported tweakable lookup with **zero ReShade, zero overlay hooks, and zero telemetry** (plus an opt-in `LoadWalkmanPlugin=0` default flag for loading `plugins\ControlWalkman.asi` only if installed separately by the user). Full C++ source code and build scripts are included in `src\` and `tools\`. Some antivirus scanners or Nexus Mods temporarily quarantine newly uploaded proxy DLLs while scanning — you can inspect the source, skip installing it (DX11 never needs it), or compile it yourself.

---

## Quick Start (1-Click)

1. Download **`Control_Universal_Fix_Pack_v2.3.0.zip`** from [**Releases**](https://github.com/abhiramraj5/control_mod_fixes_everything/releases/latest) (or clone this repository) and extract it anywhere outside `Program Files`.
2. Close *Control* (and run **Verify integrity of game files** in Steam/Epic/GOG if the game recently crashed).
3. Double-click **`1-Click Apply Control Fixes.bat`** and choose **`[1]`**.
   * **User-Permission-First:** Runs under standard user permissions and asks you to confirm your *Control* installation folder (auto-detected via Steam/Epic/GOG registry or selectable via Folder Picker / manual paste).
   * **Hardware-Aware & Refresh-Sync Audit (`v1.9.0`):** Automatically detects **true 64-bit GPU VRAM**, **system RAM**, **SSD vs mechanical HDD install**, **Ultimate Edition DLCs (`AWEData` + `TheFoundationData`)**, **battery vs AC power**, **DPI-independent native resolution & ALL supported refresh rates (Hz)**, **Windows HDR state**, **RTX 50-series / Blackwell RT crash risk**, **HAGS / ReBAR vendor rules**, **NVIDIA App Global DLSS Override**, and **Intel hybrid P-cores vs E-cores** — then gives plain-English exact sync guidance (`60 Hz` `1:1` / `120 Hz` `2:1` / `72 FPS` on fixed `144 Hz`) plus NVIDIA Alt+Z 60 FPS recording cadence tips.
   * **Preset Selection:** Pick **`[1] Smooth Playback & Max FPS`** (recommended: *Smooth 60 FPS Best Visuals* with `SpotLights=1` & `Foliage=1`), Pure DX11, Balanced, High/RT, or any exact preset manually (`1`–`8`).
   * **Automatic Backups & Optional DX12 Texture Pool Guard (`v1.3.0`):** Backs up `renderer.ini` permanently in `backups\` and `<GameFolder>\_control_fixes_backups\`, and offers the optional zero-ReShade **`ControlTexturePoolGuard` (`iphlpapi.dll`)** for DX12 to **permanently stop blurry fast-travel / puzzle textures** (`4 GB → 1024 MB`, `6 GB → 1536 MB`, `8 GB → 2048 MB`, `12 GB+ → 3072 MB`, auto-seeds `MinPoolMB=1024` on `<=9 GB` RAM systems, keeps player/NPC textures crisp with `MaxDroppedMipsPlayer=0` / `MaxDroppedMipsCharacters=0` / `MaxTexReqMs=2.0`, logs extra Northlight runtime values read-only, validates `Volumetric Light:Enable Temporal Blur`, clamps `MinPoolMB` typos, skips loader-lock thread join on process exit, and safely rotates `.prev.log` without deleting locked logs; 100% removed by Script #2).
   * **Steam-Unified Launch Options (Zero Extra Shortcuts):** Keeps **ONLY your original `Control Ultimate Edition` Steam shortcut**. On **Intel Hybrid P+E CPUs (`12th/13th/14th Gen / Core Ultra`)**, generates `cmd /c start "" /b /wait /affinity <HEX> %command% -dx12` (so Windows pins P-cores automatically). On **AMD Ryzen & standard CPUs (`11th Gen or older`)**, sets plain `-dx12` / `-dx11` (no `/affinity` needed!). Standalone `launchers\` are generated only for Epic/GOG users.
4. **Recommended for DX12 & 1+ Hour Session Stability:** Double-click **`3-Apply Windows Stability Tweaks (Admin).bat`** to cleanly & reversibly apply CFG Off (per-EXE only) plus optional `[Y/N]` MPO fix, 10s TDR Guard, GameDVR Off, Defender/CFA Guard, and detected OEM audio injector pause.
5. **In Steam (or Epic/GOG):** If Steam was open and you declined the automatic restart sync, paste the clipboard string (`Ctrl+V`) into *Control Ultimate Edition* → **Properties → General → Launch Options**, then launch from your original Steam icon.

> **Who Really Needs Which Tweaks? (Required vs. Optional):**
> * **Required on All PCs:** Script #1 (`1-Click Apply Control Fixes.bat`) + Launch API flag (`-dx12` / `-dx11`) + CFG Off (Step 1 of Script #3 for DX12 stutters).
> * **Required ONLY on Intel Hybrid P+E CPUs (`12th Gen–Core Ultra`):** The `/affinity <HEX> %command%` string (automatically omitted on AMD Ryzen & older Intel CPUs!).
> * **Recommended Optional Tweaks (Script #3 prompts `[Y/N]`):** Enable **MPO Fix** if you hit black screens (`1b8`), **10s TDR Guard + GameDVR Off + Defender/CFA Guard** for 1+ hour sessions/recording, **Audio Injector Pause** only if `Nahimic` or `ASUS Sonic Studio` is detected, and turn **Steam Overlay OFF** only when recording with another overlay (`NVIDIA Alt+Z` / Discord / AMD).

---

## Package & Repository Layout

```text
control_mod_fixes_everything/
├── 1-Click Apply Control Fixes.bat              # Main interactive menu (standard user permissions)
├── 2-Restore Original Settings.bat              # 1-click full uninstall & Windows tweak revert prompt
├── 3-Apply Windows Stability Tweaks (Admin).bat # Reversible Windows 10/11 stability tweaks (UAC)
├── scripts/
│   ├── ControlFixToolkit.ps1                    # Hardware audit, presets, PoolGuard, Steam sync, report
│   └── Apply-WindowsTweaks.ps1                  # Per-EXE CFG, MPO, TDR, GameDVR, Defender/CFA, audio hooks
├── optional/texture_pool_guard/
│   ├── iphlpapi.dll                             # Optional DX12 TexturePoolGuard v1.3.0 proxy (zero ReShade)
│   └── ControlTexturePoolGuard.ini              # User-editable PoolGuard configuration
├── src/                                         # Open-source C++ & generated proxy forwarding stubs
│   ├── ControlTexturePoolGuard.cpp
│   ├── test_pool_guard_live.cpp
│   └── generated/ (iphlpapi.def, iphlpapi_exports.h, iphlpapi_stubs.s)
├── tools/
│   ├── build_pool_guard.ps1                     # Reproducible llvm-mingw build + live binary test harness
│   └── gen_iphlpapi_proxy.py                    # System32 iphlpapi.dll export-stub generator
├── what really cause of this and what are fixed.txt  # Deep root-cause breakdown & full version changelog
├── CONTROL_ENGINE_KNOWLEDGE_BASE.md             # Northlight 0.0.518.2177 engine, sync & visual reference
└── LICENSE.txt                                  # MIT License (razzprime23)
```

*Local runtime outputs (`backups\`, `launchers\`, `DIAGNOSTIC_REPORT.txt`, `*.log`) are gitignored and never shipped in releases.*

---

## Complete Usage Guide

### 1. Interactive Menu (`1-Click Apply Control Fixes.bat`)

| Menu Option | What It Does |
| :--- | :--- |
| **`[1]` Configure / Fix Control Game Settings** | Asks to confirm game folder, runs full hardware & refresh-sync audit, backs up `renderer.ini`, applies chosen preset, cleans stale `LSAO\cache_*` folders, binds **hybrid dual-GPU laptops only** to discrete GPU (`GpuPreference=2`), optionally installs `ControlTexturePoolGuard v1.3.0` for DX12, writes `DIAGNOSTIC_REPORT.txt`, and syncs/copies Steam Launch Options. |
| **`[2]` Apply Windows Stability Tweaks Only** | Elevates `Apply-WindowsTweaks.ps1` via Admin UAC for Steps 1–6 below without modifying `renderer.ini`. |
| **`[3]` Restore Original Settings (Uninstall)** | Restores original `renderer.ini`, removes `ControlTexturePoolGuard` (only if ours, plus `.ini`/`.log`/`.prev.log`), reverts `GpuPreference`, cleans duplicate shortcuts, and clears toolkit Steam Launch Options / Overlay overrides. |
| **`[4]` Clean Personal Backups/Reports** | Deletes local `backups\`, `launchers\`, and `DIAGNOSTIC_REPORT.txt` before zipping or sharing the folder publicly. Leaves your active game folder and `_control_fixes_backups\` untouched. |
| **`[5]` Optional Custom Music Player (`FBC Walkman: Astral Tape Deck`)** | Explains and toggles `LoadWalkmanPlugin=0/1` for the optional separate **`SHÜM 1/2` & `Jukebox`** custom music player (leaves *Ashtray Maze* untouched; creates `Music\My_Playlist\` and links to the official GitHub Release — zero silent downloads!). |
| **`[0]` Exit** | Exits cleanly without making changes. |

Inside **`[1]`**, the **Goal Selection Menu** offers:
* **`[1]` Smooth Playback & Max FPS** *(Enter default — lets RTX users choose DX12 + DLSS or native DX11)*
* **`[2]` Pure DX11 Frame-Pacing Mode** *(zero DX12 texture-pool bug; best for non-RTX / min-spec)*
* **`[3]` Balanced Visuals & Clarity** *(`High8GB_DX12`, `Balanced6GB_DX12`, or `VanillaSafe6GB_DX11`)*
* **`[4]` High / Ultra + Optional Ray Tracing** *(for 8 GB+ GPUs)*
* **`[5]` Choose Any Exact Preset Manually** *(pick directly from presets `1`–`8` in the Hardware Tiers table below)*

### 2. Windows Stability Tweaks (`3-Apply Windows Stability Tweaks (Admin).bat`)

Every registry/service tweak records its previous state under `HKLM:\SOFTWARE\ControlFixToolkit\Backup` so `Restore` restores exact original values (not blind deletes):

| Step | Prompt | Exact Change | Purpose |
| :--- | :--- | :--- | :--- |
| **Step 1** | Automatic | `Set-ProcessMitigation` CFG **OFF** for `Control_DX12.exe` & `Control_DX11.exe` only | Stops DX12 indirect-call micro-stutters without weakening OS-wide CFG. |
| **Step 2** | `[Y/N]` | `HKLM:\...\Dwm\OverlayTestMode = 5` *(previous state saved; reboot recommended)* | Fixes **Type A** Windows MPO / `LiveKernelEvent 1b8` black screens. |
| **Step 3** | `[Y/N]` | `TdrDelay = 10`, `TdrDdiDelay = 10` *(only raised if `<10`; reboot recommended)* | Prevents `0x887A0006` (`DXGI_ERROR_DEVICE_HUNG`) 2s timeouts in heavy scenes or capture. |
| **Step 4** | `[Y/N]` | `GameDVR_Enabled = 0`, `AppCaptureEnabled = 0` *(per user SID)* | Stops hidden Game Bar swapchain hooks causing `CoherentGTCore.dll` `0xc0000005` CTDs. |
| **Step 5** | `[Y/N]` | Defender folder exclusion for Control folder + Controlled Folder Access EXE whitelist (if CFA enabled) | Eliminates `.rmdp` scan stutters and blocked saves under Ransomware Protection. |
| **Step 6** | `[Y/N]` *(only if detected)* | Stops & sets `Nahimic*` / `SS3Svc` / `SSUService` / `AsusAudioService*` to `Manual` | Prevents OEM audio injector DX12 crashes while Realtek/Windows sound keeps working. |

### 3. Command-Line (PowerShell) Usage — Advanced / Automation

```powershell
# Non-interactive Auto preset + no pause
powershell -NoProfile -ExecutionPolicy Bypass -File ".\scripts\ControlFixToolkit.ps1" -Mode Auto -NoPause

# Apply a specific preset to a custom install path
powershell -NoProfile -ExecutionPolicy Bypass -File ".\scripts\ControlFixToolkit.ps1" -Mode Preset -Preset SmoothPerf_DX12 -GamePath "D:\SteamLibrary\steamapps\common\Control" -NoPause

# Generate Epic/GOG launchers (optional Desktop shortcut flag)
powershell -NoProfile -ExecutionPolicy Bypass -File ".\scripts\ControlFixToolkit.ps1" -Mode Launchers -CreateDesktopShortcuts

# Restore game files & Steam settings
powershell -NoProfile -ExecutionPolicy Bypass -File ".\scripts\ControlFixToolkit.ps1" -Mode Restore -NoPause

# Windows tweaks (apply Steps 1-5 non-interactively, or revert everything)
powershell -NoProfile -ExecutionPolicy Bypass -File ".\scripts\Apply-WindowsTweaks.ps1" -InstallDir "C:\Program Files (x86)\Steam\steamapps\common\Control" -AutoApplyAll -NoPause
powershell -NoProfile -ExecutionPolicy Bypass -File ".\scripts\Apply-WindowsTweaks.ps1" -Restore -NoPause
```

*Valid `-Mode` values:* `Menu`, `Auto`, `Restore`, `Preset`, `Launchers`, `Walkman`.  
*Optional flag:* `-WalkmanMode Prompt|On|Off|Skip` (default `Prompt` — safe opt-in toggle for **`FBC Walkman: Astral Tape Deck`**).  
*Valid `-Preset` values:* `Auto`, `SmoothPerf_DX12`, `SmoothPerf_DX11`, `MinSpec4GB_DX11`, `Balanced6GB_DX12`, `VanillaSafe6GB_DX11`, `High8GB_DX12`, `HighRT8GB_DX12`, `NativeDLAA_DX12`.

### 4. Uninstall / Full Revert (`2-Restore Original Settings.bat`)

1. Close *Control* (and Steam if you want `localconfig.vdf` Launch Options / Overlay overrides cleared automatically).
2. Double-click **`2-Restore Original Settings.bat`**.
3. It restores `renderer.ini`, removes `ControlTexturePoolGuard` (`iphlpapi.dll`, `.ini`, `.log`, `.prev.log` — only if installed by this toolkit), restores `GpuPreference`, removes any leftover duplicate Desktop shortcuts, and then asks **`[Y/N]`** whether to also revert Windows CFG, MPO, TDR, GameDVR, Defender/CFA, and audio injector changes (requires Admin UAC; reboot once after reverting MPO/TDR).

---

## Optional Companion Mod: **FBC Walkman: Astral Tape Deck** (`v0.7.1`)

Want your own combat soundtrack inside *Control*'s **`SHÜM 1`**, **`SHÜM 2`**, and **`Jukebox` (Expeditions)** arenas without touching the base game?

- **Official Companion Release:** [**FBC Walkman: Astral Tape Deck (`v0.7.1`)**](https://github.com/abhiramraj5/control-fbc-walkman-astral-tape-deck/releases/latest) *(MIT open-source, separate `.asi` plugin — **NOT** bundled inside this Fix Pack so vanilla players stay minimal & clean).*
- **Why It's 100% Optional:** With `LoadWalkmanPlugin=0` (default), zero audio hooks load and there is zero effect on FPS, textures, or vanilla music.
- **What It Does When Enabled (`Option [5]`):**
  - **Exclusive `SHÜM 1` + `SHÜM 2` (all arcade modes) + `Jukebox` (Expeditions)** — outer free-roam stays completely silent with **zero `'H'` hotkey**.
  - ***Ashtray Maze (`Take Control`)* 100% Untouched** — double-locked (`YIELDED: MAZE`).
  - **Walk `<=5m` to `SHÜM 1/2` or `Jukebox`** → triggers live **`puppet::Mixer` `PUT_ON` headphone animation** → opens the sleek **`388×492` single-playlist Ordered Queue picker** (`#1 → #2 → #3`, **no shuffle**; edit anytime during a match via `ESC` Pause; `[X]` / walk away / end triggers `TAKE_OFF`).
  - **Scales smoothly to large libraries (`400–5,000+` tracks, `v0.7.1`):** Zero-copy `shared_ptr` track snapshot, `ImGuiListClipper` (constant visible-row rendering), O(1) queue badges, and a **click-to-type Search bar** (`x` clear; typing keys isolated strictly while focused so gameplay controls stay untouched).
  - **Smooth Intro Wait & Fade-In / Fade-Out** (`3.0 s` arcade intro wait + `1.5 s` fade-in, `1.2 s` fade-out) and **3 SFX-safe volume presets** (`Quiet 35%`, **`Balanced * 55%`**, `Loud 75%` — NO slider!) so *dodge, shield, evade, levitate, pickup,* and gunfire stay razor clear.
  - **Zero copyrighted audio bundled**, **100% Steam Achievements safe**, and **uninstalls in 10 seconds** (Option `[5]` → `[1] Keep OFF` and delete `plugins\ControlWalkman.asi`; your `Music\` folder is preserved).

---

## Optional `ControlTexturePoolGuard v1.3.0` (DX12 Blurry-Texture & Streaming Fix)

Installed automatically (with `[Y/N]` confirmation) when selecting a DX12 preset in Script #1, or manually by copying **`optional\texture_pool_guard\iphlpapi.dll`** and **`ControlTexturePoolGuard.ini`** next to `Control_DX12.exe`. To uninstall manually, simply delete those two files (plus generated `.log` / `.prev.log`).

### `ControlTexturePoolGuard.ini` Reference

| Key | Default | Meaning |
| :--- | :---: | :--- |
| `Enabled` | `1` | `1` = Active, `0` = Pass-through disabled without deleting the DLL. |
| `MinPoolMB` | `-1` | `-1` = Auto from DXGI VRAM budget (`4 GB→1024`, `6 GB→1536`, `8 GB→2048`, `12 GB+→3072 MB`); `0` = Leave stock `100 MB` floor; `>=256` = Custom floor in MB *(invalid typos `< -1` clamp to `-1`; `1..255` clamp to `256`)*. Toolkit auto-seeds `1024` on `<=9 GB` RAM PCs; lower to `1024` or `1280` manually if paging occurs with 6 GB RT On. |
| `BiasLimit` | `-1` | `-1` = Stock `10.0` mips limit; `0.0..4.0` = Optional max mip-blur cap (`0.0` forces sharpest textures, may hitch if VRAM overflows). |
| `MaxDroppedMipsPlayer` | `0` | **`v1.3.0`:** Prevents Jesse's face/outfit textures from dropping mips (`0` = sharpest, `1..8` = cap, `-1` = leave game default). Type- and range-clamped at runtime. |
| `MaxDroppedMipsCharacters` | `0` | **`v1.3.0`:** Prevents NPC faces/uniforms from blurring in dialogue/cutscenes (`0` = sharpest, `1..8` = cap, `-1` = leave game default). Type- and range-clamped at runtime. |
| `MaxTexReqMs` | `2.0` | **`v1.3.0`:** Per-update texture request time budget in ms (`1.0` stock → `2.0` snaps fast-travel puzzle signs sharp ~2× faster; clamped `0.5..8.0`, `-1` = leave stock). |
| `LogExtraTweakables` | `1` | **`v1.3.0`:** `1` = Logs real runtime values/ranges (read-only) once for `Update Slices`, `High/Low water MB`, `Perform update async`, `Volumetric Light:Min/Max Temporal Blur`, `Bloom:Max Luminance`, and `SSR:Clamp luminance`. |
| `EnableInDX11` | `0` | `0` = Off (recommended — DX11 has no pool-shrink bug); `1` = Also lift DX11 pool floor. |
| `LoadWalkmanPlugin` | `0` | `0` = Off (default); `1` = Safely loads optional `plugins\ControlWalkman.asi` off the worker thread (if installed separately). |
| `PollMs` | `250` | Worker poll interval in milliseconds. |
| `LogIntervalSec` | `10` | Seconds between telemetry entries in `ControlTexturePoolGuard.log`. |

### Reading `ControlTexturePoolGuard.log` (and `.prev.log`) & How to Handle Issues

* Previous session logs rotate cleanly to **`ControlTexturePoolGuard.prev.log`** on each launch (if a file is locked during rotation, the existing log is preserved instead of deleted).
* Healthy DX12 lines look like: `pool=1536 MB [min=1536, room] | bias=0.00 mips | missing=0`.
* `Tweakable '...' : X -> Y [range min..max] (APPLIED)` confirms `MaxDroppedMipsPlayer`, `MaxDroppedMipsCharacters`, and `MaxTexReqMs` applied safely inside Northlight's own bounds; read-only entries report `val=...`.
* `Volumetric Light:Enable Temporal Blur (runtime) = 0` confirms the DLL checked Northlight's runtime tweakable type safely.
* `(+X MB OVER BUDGET)` marks temporary VRAM spikes above DXGI's soft budget. **`v1.3.0` prints a one-time `TIP:`** if VRAM stays over budget for `>=30 s`: if accompanied by paging stutters, drop `MinPoolMB` to `1280` or `1024`, set `MaxDroppedMipsCharacters=1` (or `-1`), or switch to `SmoothPerf_DX11`.
* **How to disable any single `v1.3.0` tweak without uninstalling:** simply set that key to **`-1`** inside `ControlTexturePoolGuard.ini` and relaunch *Control*.

### Build From Source (Optional Verification)

Requires **Python 3** and **`llvm-mingw`** (`x86_64-w64-mingw32-clang++` at `C:\llvm-mingw\bin\`):

```powershell
# Compile iphlpapi.dll (-Wall -Wextra -Werror) and run live forwarding/DX12/DX11 tests
powershell -NoProfile -ExecutionPolicy Bypass -File ".\tools\build_pool_guard.ps1" -RunLiveTest -GameDir "C:\Program Files (x86)\Steam\steamapps\common\Control"
```

---

## Root Causes & Fixes Solved (Summary)

> For a complete internal breakdown of engine enums, Windows subsystems, and DLL mechanisms, read **[what really cause of this and what are fixed.txt](what%20really%20cause%20of%20this%20and%20what%20are%20fixed.txt)** and **[CONTROL_ENGINE_KNOWLEDGE_BASE.md](CONTROL_ENGINE_KNOWLEDGE_BASE.md)**.

| Symptom | Internal Root Cause | How `control_mod_fixes_everything` Fixes It |
| :--- | :--- | :--- |
| **Type A: Full black screen while audio plays** | Fullscreen mode (`m_eWindowMode: 2`) + `m_eAllowHDR: 1` forced on SDR screens + Windows **MPO** composition / hybrid laptop display switching (`LiveKernelEvent 1b8`) + dual overlay hooks (`CoherentGTCore.dll`). | Switches to **Borderless (`1`)**, matches **`m_eAllowHDR`** strictly to Windows HDR state (`0` on SDR), provides **MPO fix (`OverlayTestMode=5`)**, and guides single-overlay isolation. |
| **Type B: 3D scene black while HUD & white outlines stay visible** | Northlight **Volumetric Fog `NaN` / `Inf` propagation** (`volumetriclight.obj` / `deferredlight_volume.obj`, often seen in *The Foundation* / *Maintenance* / *AWE*) blanks the shaded 3D buffer while UI/wireframes draw afterward unaffected. | Instant zero-restart fix: **`ESC → Options → Display → toggle Volumetric Lighting`** (or toggle resolution) to flush the fog buffer. Keep GPU at stock clocks, or drop `m_eVolumeLightQuality: 0` if persistent. |
| **Blurry / muddy textures after fast travel (unreadable puzzles & signs)** | Stock Low zeroes `m_eTextureResolution`/`m_eLodDetail`. Worse, in **DX12 (`renderer_rmdwin10_f.dll`)**, if free DXGI VRAM dips `<64 MB` during fast travel or capture, the engine runs a **one-way pool collapse down to `~100 MB`** and ramps mip blur to **`10.0` mips** permanently until you change Texture Resolution! | **`ControlTexturePoolGuard v1.3.0` (`iphlpapi.dll`, zero ReShade)** locks a safe VRAM-scaled floor (`1024`/`1536`/`2048`/`3072 MB`, auto-`1024` on `<=9 GB` RAM), adds `MaxDroppedMipsPlayer=0`, `MaxDroppedMipsCharacters=0`, and `MaxTexReqMs=2.0`, logs extra Northlight tweakables read-only, warns after 30s sustained VRAM over-budget, safely rotates `.prev.log`, and avoids loader-lock hangs — **zero EXE/DLL edits**, full source in `src/`. |
| **Ghosting, bright/dark silhouette aura, hair fizzle & foggy edge halos** | `m_eVolumeLightQuality: 0` (coarse 3D fog grid) + `m_ePostProcessQuality: 0` (low-res edge filtering) + `720p` CNN disocclusion trails, **OR** sub-1440p Transformer hair-dither fizzle (`m_bDLSSLegacyModel: false` at `<1440p`), **OR** NVIDIA App Global **DLSS Override (`Latest` / Preset M)** oversharpening ringing + Film Grain / Motion Blur. | Uses **Medium Volumetrics (`1`)** + **High Post-Processing (`1`)** + **Ultra LOD (`2`)** + **High Shadow Filtering (`1`)**; auto-selects **83.3% (`1600x900` at 1080p) CNN (`m_bDLSSLegacyModel: true`)** at 1080p (zero hair fizzle) and native **Transformer (`false`)** at 1440p/4K (`>=7.5 GB`); disables Grain/Blur/DoF and checks NVIDIA DLSS Override. |
| **DX12 micro-stutters, long-session `0x887A0006` & combat hitches** | Windows **Control Flow Guard (CFG)** validation overhead + default **2s TDR GPU timeout** during heavy physics/capture + Windows Defender real-time `.rmdp` scans + 120–240 Hz VSync step-down drops. | Disables **CFG** *strictly* for `Control_DX12.exe` / `Control_DX11.exe`, sets reversible **10s TDR Guard (`TdrDelay=10`)**, adds optional **Defender folder exclusion + CFA whitelist**, disables `GameDVR` / detects **Nahimic & ASUS Sonic Studio**, and disables in-game VSync (`m_eVSync: 0`). |
| **Random crashes on Intel Hybrid CPUs** | Northlight engine (`rl_rmdwin10_f.dll`) thread scheduling conflicts when Windows moves threads onto Efficiency (E) cores (*Ashtray Maze* / *Foundation*). | Uses Steam Launch Options (`cmd /c start "" /b /wait /affinity <HEX> %command% -dx12`) so your **original Steam shortcut** pins P-cores automatically with zero extra shortcuts (`launchers\` for Epic/GOG). |

---

## Hardware Tiers (Min Spec to High-End)

*Official Remedy PC Specs: Minimum GTX 780 / R9 280X / 8 GB RAM (DX11); Recommended GTX 1060 / 1660 / RX 580 / 16 GB RAM; Ray Tracing RTX 2060+.*

| Preset Name | Target Hardware | API | Key Settings |
| :--- | :--- | :--- | :--- |
| **`SmoothPerf_DX12`** | RTX Laptops & Desktops prioritizing **FPS, clean hair & zero ghosting** | `-dx12` | **83.3% DLSS (`1600x900` at 1080p, CNN)** / **75%+ (`1440p/4K`, Transformer on `>=7.5 GB`)**, **Medium Volumetrics (`1`) + High Post-Process (`1`) + Ultra LOD (`2`) + High Shadows (`1`)**, **Medium Textures (`<=6.5 GB`) / High Textures (`>=7.5 GB`)**, `SpotLights=1` & `Foliage=1`, SSR Off, **Overlay Safe**. |
| **`SmoothPerf_DX11`** | Pure native frame-pacing (**GTX / AMD Radeon RX / RTX fallback**) | `-dx11` | **~5–10% higher native raster FPS** (no RT), **Zero DX12 texture bug**, High Textures (`>=5.5 GB`), **High Shadows (`1`) + Ultra LOD (`2`)**, `SpotLights=1` & `Foliage=1`, SSR Off (`0`). |
| **`MinSpec4GB_DX11`** | 3–4 GB VRAM (`GTX 780 / 1050 Ti / 1650 / R9 280X`) | `-dx11` | Medium Textures (`1`), scaled render resolution (`75–85%`, 8-px ultrawide aligned), SSR Off (`0`), Low shadows/volumetrics. |
| **`Balanced6GB_DX12`** | 6 GB RTX (`RTX 2060 / 3050 6 GB / 3060 Laptop`) | `-dx12` | **DLSS Quality / 83.3%**, **Medium Textures (`1`)** (avoids DX12 pool collapse), Medium lighting/volumetrics/SSR, **Ultra LOD (`2`)**, RT Off. |
| **`VanillaSafe6GB_DX11`** | 6 GB Non-RTX or pure DX11 (`GTX 1660 / RX 5600 XT`) | `-dx11` | Native resolution (16:9 & Ultrawide), **High Textures (`2`)**, High Shadows, Ultra LOD (`2`), Medium Volumetrics, SSR Off (`0`). |
| **`High8GB_DX12`** | 8 GB+ GPUs (`RTX 3060–5090 / RX 6700 XT+ / Arc`) | `-dx12` | High/Ultra Textures, Medium Volumetrics (`1`), DLSS Quality (auto Transformer on `1440p/4K` RTX `>=7.5 GB`), Ultra LOD (`2`). *(Cap FPS <= monitor Hz on high-end cards!)* |
| **`HighRT8GB_DX12`** | 8 GB+ RTX desiring Ray Tracing | `-dx12` | High Textures, DLSS Quality (Transformer on `1440p/4K`), **RT Opaque Reflections only** (best RT quality-to-FPS ratio). |
| **`NativeDLAA_DX12`** | High-end **8 GB+ RTX** at `1080p/1440p` wanting maximum native sharpness | `-dx12` | **100% Native Render (`DLAA`)** (no downscale blur), High/Ultra Textures, High Shadows/Volumetrics/LOD, RT Off (ultra-clean hair & edges). |

---

## DirectX 11 vs DirectX 12 — Hardware Notes

* **When DX11 (`-dx11`) is better:**
  * Non-RTX GPUs (GTX, AMD Radeon, Intel Arc, 3–4 GB min-spec), or anyone prioritizing **100% immunity from the DX12 texture-pool bug**.
  * Runs **~5–10% faster in native raster** with steady frame pacing when Ray Tracing and DLSS are not needed.
* **When DX12 (`-dx12`) is better:**
  * **NVIDIA RTX GPUs (`20/30/40/50` series):** Unlocks **DLSS Super Resolution** and **Native DLAA** (`NativeDLAA_DX12`). At **1080p**, the toolkit renders `1600x900` (`83.3%`) with Control's **CNN DLSS (`m_bDLSSLegacyModel: true`)** to avoid sub-1440p Transformer alpha-dither hair fizzle; on **`1440p / 4K` monitors with `>=7.5 GB` VRAM**, it enables the **Transformer model (`false`)** automatically for maximum spatial detail. Keep RT Off and Textures Medium (`1`) on 6 GB cards.
  * **NVIDIA App Global DLSS Override Warning:** If you enabled **DLSS Override - Model Presets = Latest** globally in the NVIDIA App, `310.9.x` Preset M/L oversharpening can trigger black outlines around boulders and bright white auras around Jesse against volumetric mist. Keep **DLSS Override = Use the 3D application setting** for `Control_DX12.exe` (detected automatically by Script #1).
  * **RTX 40 / 50 Series (`4070–5090`):** Always cap FPS at or below monitor refresh rate (`60–240 FPS`) to prevent Northlight 300+ FPS physics/stutter anomalies.
  * **AMD Radeon (`RX 580–9070`) & Intel Arc (`A750/A770/B580`):** Script #1 checks Windows **HAGS (`HwSchMode`)** — disable HAGS if AMD Adrenalin driver timeouts occur, verify **Resizable BAR (ReBAR)** is enabled in BIOS on Intel Arc for DX12, and prefer `-dx11` (`SmoothPerf_DX11`) if DX12 stutters or degrades textures.
  * **Ultrawide (`21:9` / `32:9`), High-Refresh & Audio/Controller Hygiene:** All scaled presets preserve native aspect ratios with 8-px alignment (v1.30+ supports `21:9` natively; `32:9` is flagged for community HUD/aspect mods). Set Windows audio output to **24-bit, 48000 Hz** (not `192000 Hz`) if audio crackles, and cap high-polling mice (`<= 1000 Hz`) / check Steam Input if camera pan stutters.
  * **Intel Hybrid CPUs (`12th/13th/14th Gen / Core Ultra`):** Keep BIOS microcode updated and apply the toolkit's `/affinity <HEX> %command%` Launch Option so your original Steam icon pins P-cores automatically.

---

## Overlay & Long-Session Stability Checklist

1. **Single Overlay & Multi-Brand Injector Rule:** Keep **Xbox Game Bar (`GameDVR`) OFF** (handled by Script #3), disable **Steam Overlay** when using **NVIDIA Alt+Z** / AMD recording, close **RTSS / Afterburner / Discord Overlay / Razer Cortex / Overwolf / OBS hooks / Wallpaper Engine**, and let Script #3 pause **Nahimic / ASUS Sonic Studio** injectors if running (`CoherentGTCore.dll` `0xc0000005` protection).
2. **Windows 10/11 Virtual Memory, Controlled Folder Access, VC++ & GPU Lock:** Toolkit audits **Windows Pagefile** (never disable virtual memory), **VC++ x64 Runtime (`VC_redist.x64.exe`)**, **OneDrive save sync conflicts**, **Win11 AutoHDR**, and locks **Hybrid Dual-GPU laptops** strictly to Discrete **High Performance GPU (`GpuPreference=2`)**.
3. **GPU Driver Settings (`Control_DX12.exe` / `Control_DX11.exe`):**
   * **Max Frame Rate & Monitor-Sync Rule (Zero Pulldown Judder):** Match your FPS cap cleanly to your monitor Hz (`60 FPS` on **`60 / 120 / 240 Hz`** = exact `1:1 / 2:1 / 4:1`!). On **`144 Hz` without VRR**, `144 ÷ 60 = 2.4` creates `3:2` pulldown judder — switch Windows display refresh to **`60 Hz`** (or `120 Hz` if supported) for pure locked `60 FPS`, or cap at **`72 FPS`** (`2:1`). Keep in-game `m_eVSync: 0`, driver `V-Sync: ON`, and **ONE** limiter only.
   * **Anisotropic Filtering & Shader Cache:** `16x` AF; Global **Shader Cache Size = `10 GB` or `Unlimited`** so sector transitions never evict shaders; *Prefer Maximum Performance* (per-game profile; keep laptops plugged into AC).
4. **Hybrid Laptops & Defender/TDR Guard:** Run **`3-Apply Windows Stability Tweaks (Admin).bat`** for **10s TDR Guard** + **Defender Control Folder Exclusion** + **MPO Fix (`OverlayTestMode = 5`)**, and avoid **Automatic Display Switching** (`Optimus` or `Dedicated GPU Only` instead).
5. **AMD / Intel Arc / Gameplay Bugs, Audio & Save-Softlock FAQ:**
   * **AMD & Intel Arc:** Check Windows **HAGS (`HwSchMode`)** for AMD timeouts and enable **ReBAR** in BIOS on Intel Arc for DX12.
   * **Blank Map / Unrendered Geometry:** Open Fast Travel at any Control Point and wait 3–5s for sub-map geometry; `Borderless (1)` + Defender Exclusion prevent streaming drops.
   * **Physics / Launch Jitter & Falling Through Floors:** Keep FPS capped `<= monitor Hz` (`60 FPS` laptop/capture) + P-Core pinning (`%command% /affinity`).
   * **Missing Dialogue Voices / Crackle / Cursor Freeze:** Set Windows Sound to **24-bit, 48000 Hz**, pause `NahimicService` via Script #3, disable **Steam Input** if cursor/dialogue locks, keep mouse polling `<= 1000 Hz`.
   * **Boss / AWE Investigations Sector / Save Softlocks & Cutscene Jaw FAQ:** In *Investigations Sector (`AWE`)*, Fast Travel to Central Executive & back to respawn misplaced *Fra Mauro* power cores, clear both *Eagle Limited* & *Fra Mauro* wings for *The Third Thing*, avoid Alt-Tab during AWE triggers, and restart to menu if *A Dark Place* intercom locks. Back up `userdata\<id>\870780\remote` before starting a New Game (prevents sector carryover), reset Controls if *Interact* disappears, and note that tight-lipped close-ups during Jesse's echoed lines are intentional telepathic inner monologues — spoken dialogue animates in sync once P-core affinity & CFG Off stop frame hitches (see [`what really cause of this and what are fixed.txt`](what%20really%20cause%20of%20this%20and%20what%20are%20fixed.txt)).

> **Verified Long-Session, Investigations Sector & Capture Stability Check (`v1.6.1+` / `v1.8.2`):** Verified across 46+ minute and 68+ minute DX12 gameplay with simultaneous 1080p60 hardware video capture (`0` mid-run frame gaps > 25 ms on PTS packet checks) and fresh *Investigations Sector / AWE* `PoolGuard v1.1.0+` sessions (`30m` + `7m`, peak `4610/5233 MB` VRAM) — `Volumetric Light:Enable Temporal Blur (runtime) = 0`, `pool=1536 MB [min=1536, room] | bias=0.00 mips | missing=0`, `0` over-budget samples, `0` crashes, and synced spoken cutscene dialogue. *(If minor live glitches appear while recording 60 FPS with NVIDIA Alt+Z on a 144 Hz display, switch Windows Display Refresh to `60 Hz` / `120 Hz` before recording and keep ShadowPlay Desktop Capture OFF.)*

---

## Northlight Engine (`0.0.518.2177`) Deep Binary Audit & What Players Need to Know

Verified directly against *Control Ultimate Edition* (`Build 0.0.518.2177`) binaries and shaders — **100% read-only research, zero game binaries/shaders modified on disk**:

1. **13 Live Runtime Tweakables (`xrefs=1` in `renderer_rmdwin10_f.dll`):** `PoolGuard v1.3.0` safely reads/writes Northlight's own exported `d::BaseTweakable::getTweakable()` (type-checked & clamped to `[min, max]`):
   * **Active (reversible via `-1` in `ControlTexturePoolGuard.ini`):** `Texture Streaming:Max Dropped Mips (Player)` (`0`), `Texture Streaming:Max Dropped Mips (Characters)` (`0`), and `Texture Streaming:Max texture request time per update (ms)` (`2.0` vs stock `1.0`).
   * **Read-only telemetry (`LogExtraTweakables=1`):** `Update Slices`, `Mip adjust:High/Low water MB`, `Perform update async`, `Volumetric Light:Min/Max Temporal Blur`, `Bloom:Max Luminance`, and `SSR:Clamp luminance` — logged once per session so future tuning relies on real runtime data rather than guesswork.
2. **Native Flow-Graph Crash (`rl_rmdwin10_f.dll+0x73426`, `0xC0000005`):** Register-level crash dump proof confirms `FlowConnectionManager::getOutputPinInfo` received **`RDX = 0xFFFFFFFF`** (invalid `IndirectedHandle`) and executed `mov r8d, [rax+rdx*4]`. *Why we don't blindly patch it:* `getOutputPinInfo` has no internal callers in `rl_rmdwin10_f.dll`, and faking a return pointer could silently corrupt flow graphs or quest states. **Player action:** save often, avoid Alt-Tab during *AWE*/mission triggers, and verify game files if repeated.
3. **Shader Container Audit (`volumetriclight.obj`):** Confirmed `data\shaders\build\pc_dx11\volumetriclight.obj` is **`DXBC SM 5.0`** (`12` containers) and `pc_dxil\volumetriclight.obj` is **`DXBC SM 5.1`** (`12` containers, `RDEF/ISGN/OSGN/SHEX/STAT`). Left untouched on disk so Steam *Verify integrity* stays clean and zero hash warnings occur. **Player action on Type B black 3D frames:** press `ESC → Options → Display → toggle Volumetric Lighting` to flush the buffer instantly.
4. **Menu / Pause Hitch Root Cause (`CoherentGT`):** *Control* tears down and rebuilds pause/map UI elements on unpause, causing a trademark half-second hitch; search **enzocap's *Control Pause Stutter Fix*** (`Nexus #166`) if it bothers you (note: keep only one compatible proxy loader if stacking mods).
5. **Large-Library Performance (`FBC Walkman v0.7.1`):** Fixed a scaling bottleneck for players with **`400–5,000+` custom tracks** (zero-copy `shared_ptr` snapshot, `ImGuiListClipper`, O(1) queue badges, and typing-isolated Search bar).

---

## Troubleshooting & Reporting Issues

* **Black screen with NO HUD/Pause menu (Type A):** Run Script #3 Step 2 (`OverlayTestMode = 5`), reboot once, and verify `m_eAllowHDR: 0` on SDR monitors.
* **Pitch-black 3D scene while HUD & white outlines stay sharp (Type B):** Press `ESC → Options → Display → toggle Volumetric Lighting` (instant buffer flush without restarting). Keep GPU clocks at stock.
* **Minor stutter while recording 60 FPS with NVIDIA Alt+Z:** Set Windows Display Refresh to **`60 Hz`** (or `120 Hz`) before launching and turn **ShadowPlay Desktop Capture OFF** (avoids `144 ÷ 60 = 2.4` uneven pulldown).
* **"Does *Control Ultimate Edition* on Steam already include the ray tracing & HDR fixes?"** **Yes.** Remedy's March 2025 **v1.30** update (`0.0.518.2177`) natively added **HDR**, **10-bit SDR**, the **Ultra Ray Tracing preset**, **21:9/48:9 ultrawide + FOV slider**, updated **DLSS/DLAA**, and the Kojima side mission — avoid outdated 2020–2024 HDR/RT patches, legacy `xinput1_4.dll` loaders, or risky Steam Console depot rollbacks.
* **RTX 30 / 40 / 50-Series Ray Tracing launch or save-load crashes / `nvlddmkm` resets:** Disable **both DLSS + Ray Tracing** in the **Main Menu**, load your save, then re-enable in-game; keep **`MSAA = 0`**; lower **RT bounces (`8 → 3`)**; try **NVIDIA Studio Driver** or known-good rollback (`580.88`, `595.79`, `610.88`, `616.92`); clear DX shader cache; or test **HAGS / ReBAR OFF** (`-dx11` fallback).
* **Windows 11 random CTDs (*"Optimizations for windowed games"*):** Toolkit `v2.2.0` audits `HKCU:\Software\Microsoft\DirectX\UserGpuPreferences` (`DirectXUserGlobalSettings`). If multi-GPU or RTX 30–50 setups CTD randomly, disable **Settings → System → Display → Graphics → Optimizations for windowed games** while keeping **Borderless (`1`)**.
* **AMD Radeon `1s` periodic freezes / camera-pan stutter:** Disable **AMD Fluid Motion Frames (`AFMF`)**, **Anti-Lag**, **Chill**, and **Enhanced Sync** per-game in Adrenalin Software, reset shader cache, try **`-dx11`**, or test **Borderless → Fullscreen** (helped `RX 7900 XT` mouse-pan stutter).
* **`90–96 FPS` camera-pan sweet spot & single-digit FPS decay:** On `144 Hz+` screens, capping **`90–96 FPS`** often smooths camera panning even when higher caps feel rough. If FPS decays from `60+` to single digits until pausing (or loading freezes), try **`Control Pause Stutter Fix`** (Nexus `#166`) and clear DX shader cache.
* **Startup `BEX64` / `ucrtbase.dll` (`0xc0000409`) crash:** Run Steam **Verify integrity of game files**, rename/regenerate `renderer.ini`, or disable DLSS before loading.
* **Steam Deck / Bazzite / Linux Proton crashes:** Add **`-dx11`** for *Communications Dept.* disk-room crashes, and select **Proton Experimental** if black-screening after logos (online connection needed on first launch).
* **Antivirus / Windows Defender flags `iphlpapi.dll`:** Standard heuristic warning for unsigned proxy DLLs. Inspect `src\ControlTexturePoolGuard.cpp`, rebuild locally with `tools\build_pool_guard.ps1`, or switch to **`SmoothPerf_DX11`** (does not use `iphlpapi.dll`).
* **Opening a GitHub Issue:** Go to [Issues](https://github.com/abhiramraj5/control_mod_fixes_everything/issues) and share your **GPU + VRAM size**, **RAM**, **monitor Hz**, **DX11 vs DX12**, **Windows 10/11 build**, and **relevant lines from `ControlTexturePoolGuard.log` / `.prev.log`**. *(Remove personal Windows usernames, paths, and Steam IDs before posting!)*

---

## Release Highlights

| Version | Key Changes |
| :--- | :--- |
| **`v2.3.0`** *(Latest)* | **Northlight Engine Binary Audit + `PoolGuard v1.3.0` + `FBC Walkman v0.7.1` Sync:** Verified **13 live `renderer_rmdwin10_f.dll` tweakables**, register-level **`rl_rmdwin10_f.dll+0x73426` (`RDX=0xFFFFFFFF`)** crash proof, and **`pc_dx11`/`pc_dxil` `volumetriclight.obj` (`SM 5.0`/`5.1`)** container audit. `PoolGuard v1.3.0` (`360,960` B, `[ALL LIVE TESTS PASSED]`, `0` leaks) adds **`MaxDroppedMipsPlayer=0`**, **`MaxDroppedMipsCharacters=0`**, **`MaxTexReqMs=2.0`**, read-only **`LogExtraTweakables=1`**, and 30s sustained VRAM over-budget tips (every tweak `-1` reversible!). Live in-game telemetry verification ongoing; public guides updated with full Northlight notes & how to handle issues. |
| **`v2.2.0`** | **Steam Discussions (`870780`) Dec 2026 Audit + `FBC Walkman v0.7.0` Sync:** Adds read-only **Windows 11 *"Optimizations for windowed games"*** registry audit (`SwapEffectUpgradeEnable`), **AMD `AFMF` Off** 1s-freeze warning & Fullscreen fallback (`RX 7900 XT`), **RTX 30/40/50** Main Menu disable-both **DLSS+RT → load → re-enable** / `MSAA=0` / RT bounces `8→3` / Studio Driver & rollback (`580.88`, `595.79`, `610.88`, `616.92`) tips, **`90–96 FPS`** camera-pan sweet spot, FPS decay / Pause Stutter Fix, **Steam Deck / Bazzite `-dx11`**, **`BEX64 / ucrtbase.dll 0xc0000409`** Verify Integrity note, explicit hybrid-laptop-only **`GpuPreference=2`** label, and refreshes Menu `[5]` description to **`FBC Walkman v0.7.0`**. |
| **`v2.1.0`** | **Optional Custom Music Player Choice (`FBC Walkman: Astral Tape Deck`):** Adds Menu **`[5]`**, post-PoolGuard prompt, and `-Mode Walkman -WalkmanMode On\|Off\|Skip` with plain-English explanation, safe `LoadWalkmanPlugin=0` default, automatic `Music\My_Playlist\` creation, official GitHub Release link (zero silent downloads), and Restore safety preserving user songs. |
| **`v2.0.0`** | **Universal All-Hardware & Binary-Hardening Release:** Gates hybrid P/E `/affinity` strictly to `GenuineIntel`; protects **AMD Dual-CCD X3D (`7900X3D/7950X3D/9900X3D/9950X3D`)** Game Bar (`amd3dvcache` core parking — disables `AppCapture` only!); adds **AMD Anti-Lag/Chill/Enhanced Sync**, **NVIDIA GTX**, **Intel/AMD iGPU (`70%` scaling)**, **ARM64**, **VBS/HVCI**, and **Game Pass** checks; hardens **`PoolGuard v1.2.1`** (`356 KB`, `-fvisibility=hidden -s --build-id=none -ffile-prefix-map`). |
| **`v1.9.0`** | Steam Discussions (`870780`) update: RTX 50-series Blackwell RT warning, broadened HAGS/ReBAR guidance, mechanical **HDD vs SSD** streaming check, `Ultimate Edition` DLC line, `60–90 FPS`/Steam Overlay/shader warm-up/`Alt+Enter` tips, `v1.30` FAQ, Proton note, and **`PoolGuard v1.2.0`** opt-in `LoadWalkmanPlugin=0` loader (default OFF). |
| **`v1.8.2`** | Fixed `Launch-Control-Optimized.ps1` escaped-quote regex (`\"\"`) for P-core Steam commands; `PoolGuard v1.1.2` removes redundant `DeleteFileW` after `MoveFileExW` rotation; added *Investigations Sector (`AWE`)* softlock fixes & Dec 21 PTS capture audit (`0` gaps > 25 ms). |
| **`v1.8.1`** | `PoolGuard v1.1.1` `lpvReserved` loader-lock-safe detach, bool validation for `Volumetric Light:Enable Temporal Blur`, `MinPoolMB` clamping; lossless `OverlayTestMode` backup/restore & `$backupPath` CFA fix; `144 Hz` Alt+Z recording tips. |
| **`v1.8.0`** | Universal refresh-sync math (`EnumDisplaySettingsW`), `Smooth 60 FPS Best Visuals` (`SpotLights=1`, `Foliage=1`), `PoolGuard v1.1.0` (`.prev.log` rotation, over-budget tags, `<=9 GB` RAM auto-seed), and `CONTROL_ENGINE_KNOWLEDGE_BASE.md`. |
| **`v1.7.0`** | Introduced zero-ReShade `ControlTexturePoolGuard` (`iphlpapi.dll`) fixing DX12 `~100 MB` one-way texture pool collapse. |
| **`v1.6.x`** | 46m+ verified DX12 capture stability notes, required-vs-optional tweak guide, conditional `/affinity` (Intel Hybrid only), Win10/11 CFA/Pagefile/VC++/OneDrive audits, Hybrid GPU lock (`GpuPreference=2`). |
| **`v1.5`** | Single original Steam shortcut (`%command%` P-core affinity, zero duplicate shortcuts) & gameplay/softlock guides. |
| **`v1.2–v1.4`** | TDR 10s guard, GameDVR/Nahimic/Defender fixes, `LSAO` cleanup, ultrawide & AMD/Arc diagnostics, 1080p CNN vs 1440p/4K Transformer, `NativeDLAA_DX12`, and NvAPI DLSS Override check. |

---

## Why Legacy `tweakables.xml` (`4096 MB`) & Old DLL Loaders Are Excluded

* **Why `tweakables.xml` (`4096 MB`) hurts 4–6 GB GPUs:** Forcing `Target texture pool size MB = 4096` + `Min Pool Size MB = 2048` locks 4 GB of VRAM strictly for textures (starving framebuffers, shadow maps, and video encoders), while `ObjectScaleOverride = 3.0` + `Hierarchy LOD:Distance scale = 3.0` triples draw distance and spikes CPU/GPU heat.
* **Legacy DLL Loaders on v1.30+ (`0.0.518.2177`):** The March 2025 v1.30 update rewrote executables and shaders, breaking legacy `xinput1_4.dll` plugin loaders (`Control Plugin Loader`).
* **Optional Community Companion Fixes (Advanced Users):**
  * **High/Ultra DX12 Texture Streaming Fix:** Search for **Gabarsolon's `ControlStreamingFix`** (`GitHub: Gabarsolon/texture-streaming-fixes` / Nexus Mods #80) with ReShade 6.x+ add-on support.
  * **Menu/Map Pause Stutter Fix:** Search for **enzocap's *Control Pause Stutter Fix*** (Nexus Mods #166) or keep Steam/Discord/NVIDIA overlays off when pausing.
  * **DLSS Frame Generation (RTX 40/50):** Search for **`Frooglemcdoo/Control-FG`** (`GitHub`) for Community HDR/Streamline Frame Generation notes on v1.30+.

---

## Credits & Attribution

* **Author & Toolkit Engineering:** `razzprime23`
* **Community Research & MIT Credits:**
  * **Gabarsolon (`Gabarsolon/texture-streaming-fixes`, MIT License)** — root-cause disassembly of `renderer_rmdwin10_f.dll` (`TextureResourceStreamManager::update` / `adjustMipBias`) and `d::BaseTweakable::getTweakable` tweakable names used by our zero-ReShade `ControlTexturePoolGuard` (`iphlpapi.dll`).
  * PCGamingWiki contributors (Control Flow Guard DX12 stutter fix, Hybrid CPU P-core affinity research, DX11 SSR/DX12 texture pool findings) and Remedy's v1.30 PC documentation.
* **Steam Achievements:** 100% safe — `renderer.ini` configuration, launch flags, CFG/MPO Windows settings, and processor affinity do not disable achievements.
