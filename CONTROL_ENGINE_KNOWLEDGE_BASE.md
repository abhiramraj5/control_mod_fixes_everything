# Control & Control Ultimate Edition — Northlight Engine Knowledge Base

**Author / Maintainer:** `razzprime23`  
**Target Build:** *Control* / *Control Ultimate Edition* (Steam / Epic / GOG — **Update v1.30+ / Build `0.0.518.2177`**)  
**Purpose:** Single persistent, hardware-generic engineering reference documenting every verified Northlight engine root cause, crash signature, black-screen type, texture-streaming flaw, frame-pacing / monitor-sync formula, and best-visuals locked **60 FPS** configuration so every player and future fix-pack update builds on ground truth rather than guesswork.

---

## 1. Engine & Folder Architecture Map

| Component | Role in *Control* (`0.0.518.2177`) | Key Verified Details |
| :--- | :--- | :--- |
| `Control.exe` | Launcher UI (`1.1.0.0`) | Shows DX11/DX12 prompt unless bypassed with `-dx11` / `-dx12`. Passes CPU affinity mask to child binary. |
| `Control_DX12.exe` | DX12 executable (`Game_rmdwin10_f`) | Supports DLSS (`nvngx_dlss.dll`), Ray Tracing, HDR. Vulnerable to DX12 pool collapse & CFG stalls. |
| `Control_DX11.exe` | DX11 executable (`Game_rmdwin7_f`) | ~5–10% faster native raster without RT/DLSS. **No DX12 pool shrink bug**, but still has DX11 volumetric `NaN` fog bug and SSR grain. |
| `rl_rmdwin10_f.dll` | Remedy runtime library | Exports `d::BaseTweakable::getTweakable` (`+0x1DC950`), imports `IPHLPAPI.DLL` (`IcmpCreateFile`, `IcmpSendEcho`). |
| `renderer_rmdwin10_f.dll` | DX12 renderer | Hosts texture streamer (`TextureResourceStreamManager::update`), `adjustMipBias`, volumetric/fog/bloom passes, `renderer.ini` enums. |
| `d3d_rmdwin10_f.dll` | D3D12 / DXGI wrapper | Exports `d3d::DeviceUtil::getVideoMemory(usage, budget)`. Imports `dxgi.dll`, `d3d12.dll`. |
| `coherentgtcore.dll` / `coherentuigt.dll` | UI / HUD / Pause / Map | Renders HUD, health bar, map, and menus in a separate pass **after** 3D bloom/tonemapping. Sensitive to stacked overlays & audio hooks (`0xc0000005`). |
| `nvngx_dlss.dll` | NVIDIA DLSS (`v310.2.1.0`) | Supports legacy CNN (`m_bDLSSLegacyModel: true`) and Transformer Preset K (`false`). |
| `data\shaders\build\pc_dx11\` & `pc_dxil\` | Precompiled `RFX` shader packs (`*.obj`) | Includes `volumetriclight.obj`, `deferredlight_volume.obj`, `bloomx86CS.obj`. `0.0.518.2177` hashes differ from older `0.0.517.915`. |
| `data_packfiles\*.bin` / `*.rmdp` | Asset & dialogue archives | Stores textures, geometry, and pre-baked `*_regression.binanimclip` facial clips (`ep100-000-generic.bin`). |
| `renderer.ini` | User display/graphics config | JSON schema `objectVersion: 22` (49 keys). Single-tab UTF-8. |

---

## 2. The 3 Distinct "Black Screen" Types (Never Confuse Them!)

| Type | Exact Symptom | Real Internal Root Cause | Proven Fix / Recovery |
| :--- | :--- | :--- | :--- |
| **Type A — OS / Display Blackout** | **Entire screen is black** (NO HUD, NO Pause menu), game audio keeps playing. Event Viewer logs `LiveKernelEvent 1b8 / 141`. | `m_eWindowMode: 2` (Exclusive Fullscreen) + `m_eAllowHDR: 1` forced on SDR screens + Windows **MPO** composition / hybrid laptop display switching. | Set `m_eWindowMode: 1` (Borderless), match `m_eAllowHDR` strictly to OS HDR (`0` on SDR), apply **MPO fix (`OverlayTestMode=5`)**, disable Automatic Display Switching. |
| **Type B — Shaded 3D Blackout (HUD Visible)** | **3D world goes pitch-black**, while **HUD, objective text, health bar, crosshair, enemy HP, white wireframe object outlines, and Pause menu stay sharp at 60 FPS** with live audio (seen frequently in *Foundation*, *Maintenance Restricted Area*, *AWE*). | Northlight **Volumetric Fog / Lighting `NaN` / `Inf` propagation**: unguarded divisions / nonfinite RGB outputs inside `volumetriclight.obj` and `deferredlight_volume.obj` contaminate the fog lighting/history pass and blank the 3D buffer (UI & wireframe highlights draw afterward, unaffected). Factory/manual GPU overclocks and RT Transparent Reflections can trigger it more often. | **Instant in-game recovery:** Press `ESC` → **Options → Display → toggle `Volumetric Lighting`** (or toggle resolution up/down and back) to flush the fog buffer. **Mitigation:** Keep GPU at stock clocks, avoid RT Transparent Reflections on unstable/tight GPUs, and optionally test `m_eVolumeLightQuality: 0`. *(Note: `danl12353231/Control-the-game-dx11-blackscreen-fix` proves the exact byte-level shader bug on DX11 build `0.0.517.915`; `0.0.518.2177` `pc_dx11`/`pc_dxil` hashes differ and DXIL requires validator re-signing.)* |
| **Type C — Delayed CTD / Hang Blackout** | Black freeze or instant crash to desktop after 20–90+ minutes (`CoherentGTCore.dll` `0xc0000005` or `0x887A0006 DXGI_ERROR_DEVICE_HUNG`). | Multiple hooking overlays (`Steam` + `NVIDIA Alt+Z` + `GameDVR` + `Discord` + `RTSS` + `Razer`/`Overwolf`), OEM audio injectors (`Nahimic` / `ASUS Sonic Studio`), or Windows' default **2s TDR** GPU timeout during heavy boss scenes/capture. | Keep **1 overlay active**, disable `GameDVR`, pause OEM audio injectors via Script #3, set **`TdrDelay=10` / `TdrDdiDelay=10`**, add Defender/CFA exclusion for `.rmdp` streaming. |

---

## 3. Verified Crash, Texture & Engine Bugs (`0.0.518.2177`)

1. **DX12 One-Way Texture Pool Collapse (`~100 MB` + `10.0` mip blur):**
   * *Cause (`renderer_rmdwin10_f.dll`, credited to `Gabarsolon/texture-streaming-fixes`, MIT):* When `(budget - usage) < 64 MB` during fast travel or capture spikes, `TextureResourceStreamManager::update()` runs `pool = (1 - usage/budget)*orig + (usage/budget)*100` and **never grows back** until `Texture Resolution` is changed. `adjustMipBias()` adds `+0.1` blur per update up to `10.0` mips, ruining signs, puzzles, badges, and faces.
   * *Live tweakable defaults verified in `0.0.518.2177`:* `Target texture pool size MB = 1024 (0..4095)`, `Mip adjust:High water MB = 50`, `Low water MB = 100`, `Max texture request time per update (ms) = 1.0`, `Update Slices = 8`.
   * *Fix (`ControlTexturePoolGuard v1.2.1` / `iphlpapi.dll`, zero ReShade):* Auto-sizes floor (`4 GB → 1024 MB`, `6 GB → 1536 MB`, `8 GB → 2048 MB`, `12 GB+ → 3072 MB`) and locks `shrink = INT32_MIN` at the floor. Verified over 92+ min sessions (and `1h 49m` Dec 23 run) with `pool=1536 MB | bias=0.00 mips | missing=0` even through temporary over-budget spikes. *(Over-budget tip: on 8 GB system RAM, single-channel RAM, or 6 GB RT-On PCs, lower `MinPoolMB=1024` or `1280` in `ControlTexturePoolGuard.ini` if paging stutter occurs.)*
   * *DX11 difference:* `renderer_rmdwin7_f.dll` has **no** pool-shrink code.
2. **Flow-Graph Access Violation (`rl_rmdwin10_f.dll + 0x73426`, `0xC0000005`):**
   * *Verified disassembly:* `r::FlowConnectionManager::getOutputPinInfo(IndirectedHandle const&)` (`mov r8d, [rax+rdx*4]`) reading an invalid/stale `IndirectedHandle` index during mission/node unload or transitions. This is a native Remedy scripting crash—unrelated to `getTweakable` (`+0x1DC950`) or `ControlTexturePoolGuard`.
3. **DX12 CFG Micro-Stutters & Intel Hybrid E-Core Crashes:**
   * Disable **Control Flow Guard (CFG)** *per-EXE* only for `Control_DX12.exe` / `Control_DX11.exe`.
   * On **Intel Hybrid P+E CPUs (`12th Gen+` / `Core Ultra`) ONLY**, pin P-cores via Steam Launch Options: `cmd /c start "" /b /wait /affinity <HEX> %command% -dx12` (zero extra shortcuts). AMD Ryzen & older Intel CPUs use plain `-dx12` / `-dx11`.
4. **Ghosting, White/Black Silhouette Halos & Hair Fizzle:**
   * Caused by `m_eVolumeLightQuality: 0` + `m_ePostProcessQuality: 0` + `m_bFilmGrain: true` + sub-1440p Transformer DLSS hair dither + **NVIDIA App Global DLSS Override (`Latest` / Preset M)** oversharpening ringing.
   * Fix: `m_bFilmGrain: false`, `m_bVignette: false`, `m_bDepthOfField: false`, `m_eMotionBlur: 0`, `m_ePostProcessQuality: 1`, `m_eLodDetail: 2`, `m_eShadowResolutionQuality: 1`, `m_eShadowFilteringQuality: 1`, `1600×900 → 1080p` CNN (`m_bDLSSLegacyModel: true`) on 1080p (Transformer `false` on `1440p/4K >=8 GB`), NVIDIA App DLSS Override = *Use the 3D application setting*.
5. **Other Engine & Gameplay Bugs:**
   * Cutscene close-up softness = hardcoded cinematic DoF + `900p` hair alpha; closed-mouth echoed lines = intentional telepathic inner monologues (spoken dialogue animates normally once P-core affinity & CFG Off stop hitches).
   * Pause/map hitch (`CoherentGT`), >120 FPS Launch physics jitter, New Game sector carryover (`userdata\<id>\870780\remote`), Interact keybind reset, Steam Input cursor freeze, >48 kHz audio crackle (`24-bit 48000 Hz`), AMD HAGS timeouts, Intel Arc ReBAR requirement, broken legacy `xinput1_4.dll` loaders & harmful `4096 MB` `tweakables.xml` on 4–6 GB GPUs.
   * Note on `Volumetric Light:Enable Temporal Blur`: Verified `val=0` at DLL initialization (`renderer_rmdwin10_f.dll`); `Bloom:*` and `Exposure:*` tweakables are not exposed in the Final build at DLL load.

---

## 4. Ultra-Smooth Locked `60 FPS` + Best-Visuals Blueprint (Public & Monitor-Sync Math)

### A. Exact Refresh-Rate Sync Rules (Eliminate Pulldown Judder!)
* **`60 FPS` on a `60 Hz` display:** Exact **`1:1`** (`16.67 ms` per frame) → **butter smooth**.
* **`60 FPS` on a `120 Hz` display:** Exact **`2:1`** (`16.67 ms` = 2 refreshes) → **butter smooth**.
* **`60 FPS` on a `144 Hz` display:** **`144 ÷ 60 = 2.4` (NOT an integer!)**
  * **With VRR / G-SYNC / Adaptive-Sync ON:** `60 FPS` runs inside the VRR window with zero judder. *(Keep driver V-Sync ON + external cap `60.00 FPS` + in-game `m_eVSync: 0`.)*
  * **On a fixed `144 Hz` panel (no VRR, or laptop panels exposing only `60, 144 Hz`):** Switch Windows display refresh to **`60 Hz`** for exact **`1:1` locked `60 FPS`**, OR cap at **`72 FPS`** (`144 ÷ 2 = 2:1`, `13.89 ms`) / **`48 FPS`** (`144 ÷ 3 = 3:1`, `20.83 ms`).
* **Golden Rule for Frame Limiters:** Set in-game **`m_eVSync: 0`**, driver **V-Sync: ON** (for tear-free presentation), and **ONE** precise limiter only (RTSS `60.00 FPS` or NVIDIA Driver `Max Frame Rate = 60` or Special K — never stack multiple caps!).

### B. Best Visuals at Locked `60 FPS` (Digital Foundry + Northlight Verified)

| `renderer.ini` Key | Best 60 FPS Visuals (6 GB VRAM) | Best 60 FPS Visuals (8 GB+ VRAM) | Why (Visual Impact vs. Cost / Risk) |
| :--- | :---: | :---: | :--- |
| `m_eTextureResolution` | `1` *(+ PoolGuard `1536 MB`)* | `2` or `3` *(+ PoolGuard `2048 MB`)* | Crisp surfaces without overflowing VRAM budget. |
| `m_eTextureFilteringQuality` | `2` (High/16x) | `2` (High/16x) | Practically free; sharp floors & signs at oblique angles. |
| `m_eLodDetail` | `2` (Ultra/High) | `2` (Ultra/High) | Eliminates jagged boulders & pop-in. |
| `m_eShadowResolutionQuality` | `1` (High) | `1` (High) | Sharp shadows without Ultra frame-time hit. |
| `m_eShadowFilteringQuality` | `1` (High) | `1` (High) | Clean shadow edges, negligible cost. |
| `m_eSSAOQuality` | `1` (Medium) | `1` or `2` | Essential grounding & brutalist room depth. |
| `m_eVolumeLightQuality` | `1` *(or `0` if Type B blackout hits often)* | `1` (Medium) | ~12% faster than High with minimal visual loss; avoids coarse fog blocks (watch for Type B `NaN` blackout in *Foundation*). |
| `m_eVolumetricSpotLightQuality` | `1` (optional visual boost) | `1` | Richer spotlight cones; test VRAM headroom first. |
| `m_eSSRQuality` | `0` *(or `1` Medium if VRAM ok)* | `1` (Medium) | ~7% faster than High with cleaner rough-surface reflections. |
| `m_ePostProcessQuality` / `m_eEffectQuality` / `m_eBuffersQuality` | `1` / `1` / `1` | `1` / `1` / `1` | Clean edge filtering & destruction particles. |
| `m_eFoliageQuality` | `0` or `1` | `1` | Minor cost in Research/Planters. |
| `m_bFilmGrain` / `m_bVignette` / `m_bDepthOfField` / `m_eMotionBlur` | `false` / `false` / `false` / `0` | Same | Removes TAA shimmer, blur & ghosting trails. |
| Ray Tracing keys | All `0` | Optional `Opaque Reflections` (`1`) only | RT on 6 GB VRAM pushes past DXGI budget & increases blackout/stutter risk. |
| `m_bDLSSLegacyModel` | `true` at `1080p` (`83.3%` `1600×900`) | `false` (Transformer) at `1440p/4K` | Zero hair fizzle at 1080p; razor-sharp upscaling at 1440p/4K. |
| `m_eWindowMode` / `m_eAllowHDR` / `m_eVSync` / `m_bUncapFPS` | `1` / match OS HDR (`0` SDR) / `0` / `false` | Same | Prevents Type A blackouts & VSync integer step-down drops. |

---

## 5. Shipped Releases (`v1.8.0`–`v1.8.2`) & Future Research Backlog
1. **Done (`v1.8.0`–`v1.8.1` — `ControlTexturePoolGuard v1.1.0–v1.1.1`):** `.prev.log` rotation preserves crash/blackout session logs on relaunch; logs `Volumetric Light:Enable Temporal Blur` live runtime state (bool-validated) and `(+X MB OVER BUDGET)` warnings; clamps invalid `MinPoolMB` typos; uses `lpvReserved` loader-lock-safe detach; `ControlFixToolkit.ps1` auto-seeds `MinPoolMB=1024` on `<=9 GB` RAM systems.
2. **Done (`v1.8.0`–`v1.8.1` — Universal Sync, Restore Safety & Visual Presets):** Enumerates all supported refresh rates (`EnumDisplaySettingsW`) for exact `60/120/144/165/240 Hz` sync advice, warns on laptop battery power, deduplicates GPU-preference helpers, backs up `OverlayTestMode` losslessly, ensures `$backupPath` exists before `DefenderAllowedApps`, and bumps `SmoothPerf_DX12`/`DX11` (`m_eVolumetricSpotLightQuality: 1`, `m_eFoliageQuality: 1`).
3. **Future Research — `0.0.518.2177` `pc_dxil` / `pc_dx11` Volumetric `NaN`-Guard Shader Deltas:** Verified `pc_dx11/volumetriclight.obj` (`77,901` B, 12 `DXBC` chunks, `76,152` B) and `pc_dxil/volumetriclight.obj` (`79,665` B, 12 `DXBC` chunks, `77,916` B); requires hash-matched delta tooling plus `dxil.dll` validator signing for DX12 before shipping any shader patch.
4. **Live Verified `v1.8.2` / `PoolGuard v1.1.2` + Investigations Sector (`AWE`) & PTS Audit (Dec 21, 2026):** `30m + 7m` DX12 runs (including *Investigations Sector / AWE*) confirmed `Volumetric Light:Enable Temporal Blur (runtime) = 0`, `pool=1536 MB [min=1536, room] | bias=0.00 mips | missing=0`, peak `4610/5233 MB` VRAM, `0` crashes; `ffprobe` PTS audit confirmed `0` mid-run gaps `>25 ms` across `16:48`, `17:58`, and `18:03` 1080p60 captures (visually confirming portable floodlight volumetric cone + Telekinesis debris triggers Type B blackouts while holding locked 60 FPS). `v1.8.2` fixes `Launch-Control-Optimized.ps1` escaped-quote regex (`\"\"`), removes redundant `DeleteFileW(g_log_path)` on rotation, and documents *AWE* softlocks (*Fra Mauro* power core reset, *The Third Thing* both wings, *A Dark Place* intercom, no Alt-Tab during triggers).
5. **Shipped `v1.9.0` / `PoolGuard v1.2.0` (Dec 22, 2026):** Incorporates live Steam Community (`870780`) findings (RTX 50-series Blackwell RT warning, broadened HAGS/ReBAR vendor guidance, HDD vs SSD install check, `Ultimate Edition` DLC line, `60–90 FPS`/Steam Overlay/shader warm-up/`Alt+Enter`, `v1.30` FAQ, Proton note) and adds opt-in `LoadWalkmanPlugin=0` default worker-thread loader for the separate `ControlWalkman.asi` custom music player (zero conflict with `winmm.dll` / `Better Playback Controls`).
6. **Shipped `v2.0.0` / `PoolGuard v1.2.1` (Dec 22, 2026):** Universal all-vendor hardware & security hardening pass — Intel-only P/E `/affinity` gate, **AMD Dual-CCD X3D Game Bar protection** (`AppCaptureEnabled=0` only), AMD Anti-Lag/Chill/Enhanced Sync, GTX/iGPU (`70%`)/ARM64/VBS-HVCI/Game Pass checks, and stripped/path-mapped `iphlpapi.dll` (`356,864` B, `SHA-256: 9F444420...`).
7. **Shipped `v2.2.0` (Dec 25, 2026 — Steam `870780` Audit + `FBC Walkman v0.7.0` Companion):** Added read-only **Windows 11 *"Optimizations for windowed games"*** check (`SwapEffectUpgradeEnable`), **AMD `AFMF` Off** 1s-freeze & Fullscreen fallback (`RX 7900 XT`), **RTX 30/40/50** Main Menu disable-both **DLSS+RT → load → re-enable** / `MSAA=0` / RT bounces `8→3` / Studio Driver & rollback (`580.88`, `595.79`, `610.88`, `616.92`), **`90–96 FPS`** camera-pan sweet spot, Pause Stutter Fix (`#166`), Steam Deck / Bazzite `-dx11`, `BEX64 / ucrtbase.dll 0xc0000409` Verify Integrity note, explicit hybrid-only `GpuPreference=2`, and `FBC Walkman v0.7.0` Menu `[5]` description.
8. **Shipped `v2.3.0` / `PoolGuard v1.3.0` (Dec 25, 2026 — Deep Northlight Binary Audit + `FBC Walkman v0.7.1`):** See Section 6 below.

---

## 6. Deep Northlight Binary Audit (`0.0.518.2177`, Dec 25, 2026) & Player Handling Guide

1. **13 Live Runtime Tweakables (`xrefs=1` in `renderer_rmdwin10_f.dll`):**
   | Tweakable Name | Action in `PoolGuard v1.3.0` | INI Override (`-1` = Stock) | Purpose |
   | :--- | :--- | :--- | :--- |
   | `Texture Streaming:Max Dropped Mips (Player)` | Applied (`0`) | `MaxDroppedMipsPlayer` | Keeps player face/outfit crisp across transitions. |
   | `Texture Streaming:Max Dropped Mips (Characters)` | Applied (`0`) | `MaxDroppedMipsCharacters` | Keeps NPC faces/uniforms crisp in dialogue/cutscenes. |
   | `Texture Streaming:Max texture request time per update (ms)` | Applied (`2.0`) | `MaxTexReqMs` | Doubles stock `1.0 ms` budget so puzzle signs sharpen faster. |
   | `Update Slices`, `High/Low water MB`, `Perform update async` | Read-only log | `LogExtraTweakables=1` | Verifies real runtime streaming configuration. |
   | `Volumetric Light:Min/Max Temporal Blur`, `Bloom:Max Luminance`, `SSR:Clamp luminance` | Read-only log | `LogExtraTweakables=1` | Captures exact live defaults before any lighting tuning. |
   *All writes validate tweakable type (`int`/`float`) and clamp strictly inside `[min, max]` (`0xB4`/`0xB8`).*
2. **Exact `FlowConnectionManager::getOutputPinInfo` Crash Proof (`rl_rmdwin10_f.dll+0x73426`):**
   * Verified DX12 crash dump: `RDX = 0xFFFFFFFF` (invalid `IndirectedHandle`), `mov r8d, [rax+rdx*4]` → `0xC0000005`. Zero direct internal callers inside `rl_rmdwin10_f.dll`. Intentionally left unpatched on disk to avoid corrupting flow graphs.
   * **Player guidance:** Avoid Alt-Tab during *AWE*/mission triggers, save regularly, and run Steam **Verify integrity** if recurring.
3. **`volumetriclight.obj` Shader Bytecode Audit (Zero Disk Edits):**
   * `pc_dx11\volumetriclight.obj`: `12` **`DXBC SM 5.0`** containers (`RDEF/ISGN/OSGN/SHEX/STAT`).
   * `pc_dxil\volumetriclight.obj`: `12` **`DXBC SM 5.1`** containers (`RDEF/ISGN/OSGN/SHEX/STAT`).
   * Kept untouched on disk so integrity checks stay clean; flush Type B black 3D frames anytime via `ESC → Options → Display → toggle Volumetric Lighting`.
4. **Pause/Map Hitch (`CoherentGT`) & Large-Library Music Scaling (`FBC Walkman v0.7.1`):**
   * Unpausing tears down and rebuilds menu UI elements (optional community fix: *Control Pause Stutter Fix*, Nexus `#166`).
   * `FBC Walkman v0.7.1` upgrades large-library handling (`400–5,000+` tracks): zero-copy `shared_ptr` track snapshot, `ImGuiListClipper`, O(1) queue badges, and typing-isolated Search bar.
5. **Sustained VRAM Over-Budget Handling (`v1.3.0`):** If `ControlTexturePoolGuard.log` logs the new `>=30 s` sustained over-budget `TIP:` alongside paging stutters, drop `MinPoolMB` to `1280` or `1024`, relax `MaxDroppedMipsCharacters=1` (or `-1`), or use `SmoothPerf_DX11`.
