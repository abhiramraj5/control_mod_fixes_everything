# Control & Control Ultimate Edition — Universal 1-Click Fix Pack

**Author:** `razzprime23`  
**License:** MIT

A safe, reversible, hardware-aware optimization and stability toolkit for **Control** and **Control Ultimate Edition** (Steam, Epic Games, and GOG — tested through **Update v1.30+ / Build `0.0.518.2177`**).

Engineered to resolve **black screens (`LiveKernelEvent 1b8`)**, **blurry/muddy textures**, **TAA/DLSS ghosting**, **DX12 Control Flow Guard micro-stutters**, **Intel hybrid CPU E-core crashes**, and **overlay hook conflicts (`CoherentGTCore.dll`)** across all PC hardware tiers — from official **Minimum Spec PCs (3–4 GB VRAM / GTX 780 / R9 280X)** to **6 GB mid-range GPUs** and **8 GB+ RTX/Radeon desktops & laptops** — with **zero game binary tampering**, permanent backups, and **100% Steam Achievements safety**.

---

## Quick Start (1-Click)

1. Close *Control* (and run **Verify integrity of game files** in Steam/Epic/GOG if the game recently crashed).
2. Double-click **`1-Click Apply Control Fixes.bat`** and choose **`[1]`**.
   * **User-Permission-First:** Runs under standard user permissions and asks you to confirm your *Control* installation folder (auto-detected via Steam/Epic/GOG registry or selectable via Folder Picker / manual paste).
   * **Hardware-Aware & Refresh-Sync Audit (`v1.8.2`):** Automatically detects **true 64-bit GPU VRAM**, **system RAM**, **battery vs AC power**, **DPI-independent native resolution & ALL supported refresh rates (Hz)**, **Windows HDR state**, and **Intel hybrid P-cores vs E-cores** — then gives plain-English exact sync guidance (e.g., `60 Hz` `1:1` / `120 Hz` `2:1` / `72 FPS` on fixed `144 Hz`) plus NVIDIA Alt+Z 60 FPS recording cadence tips.
   * **Preset Selection:** Pick **`[1] Smooth 60 FPS Best Visuals`** (auto-tuned for laptops, overlay recording, and rich stutter-free gameplay: `SpotLights=1` & `Foliage=1` enabled!) or choose Pure DX11, Balanced, High/RT, or any exact preset manually.
   * **Automatic Backups & DX12 Texture Pool Guard (`v1.8.2` / Guard `v1.1.2`):** Saves a permanent backup of your original `renderer.ini` in `backups\` and `<GameFolder>\_control_fixes_backups\`, and offers the optional zero-ReShade **`ControlTexturePoolGuard` (`iphlpapi.dll`)** for DX12 to **permanently stop blurry fast-travel / puzzle textures** (`4 GB → 1024 MB`, `6 GB → 1536 MB`, `8 GB → 2048 MB`, `12 GB+ → 3072 MB`, auto-seeds `MinPoolMB=1024` on `<=9 GB` RAM systems, clamps `MinPoolMB` typos, skips loader-lock thread join on process exit, safely rotates `.prev.log` without deleting locked logs, validates & logs `Volumetric Light:Enable Temporal Blur`, and marks `(+X MB OVER BUDGET)` warnings; source in `src\`, 100% removed by Script #2).
   * **Steam-Unified Launch Options (Zero Extra Shortcuts):** Keeps **ONLY your original `Control Ultimate Edition` Steam shortcut**. On **Intel Hybrid P+E CPUs (`12th/13th/14th Gen / Core Ultra`)**, generates `cmd /c start "" /b /wait /affinity <HEX> %command% -dx12` (so Windows pins P-cores automatically). On **AMD Ryzen & standard CPUs (`11th Gen or older`)**, sets plain `-dx12` / `-dx11` (no `/affinity` needed!). Standalone `launchers\` remain strictly for Epic/GOG users.
3. **Recommended for DX12 & 1+ Hour Session Stability:** Double-click **`3-Apply Windows Stability Tweaks (Admin).bat`** to cleanly & reversibly apply:
   * Disable **Control Flow Guard (CFG)** strictly for `Control_DX12.exe` and `Control_DX11.exe` (does *not* weaken OS-wide CFG).
   * Optionally disable **Windows Multiplane Overlay (MPO)** (`OverlayTestMode = 5`) to eliminate `LiveKernelEvent 1b8` display blackouts on affected Windows 10/11 setups.
   * Optionally enable **10-Second GPU TDR Timeout Guard** (`TdrDelay = 10`, `TdrDdiDelay = 10`) to prevent `0x887A0006` (`DXGI_ERROR_DEVICE_HUNG`) crashes during heavy late-game encounters (*Anchor*, *Former*, *Mold-1*, *Ashtray Maze*) or long capture sessions.
   * Optionally disable **Xbox Game Bar / GameDVR Capture**, exclude the Control folder from **Windows Defender** + **Controlled Folder Access**, and pause detected **Nahimic / ASUS Sonic Studio audio injectors** across all PC brands to prevent `CoherentGTCore.dll` (`0xc0000005`) crashes, blocked saves, and `.rmdp` stalls.
4. **In Steam (or Epic/GOG):** If Steam was open, paste what the script copied (`Ctrl+V`) into *Control Ultimate Edition* → **Properties → General → Launch Options** (`cmd /c start "" /b /wait /affinity <HEX> %command% -dx12` **only on Intel Hybrid CPUs**, or plain **`-dx12` / `-dx11`** on Ryzen & standard CPUs), then launch from your original Steam icon.

> **Who Really Needs Which Tweaks? (Required vs. Optional):**
> * **Required on All PCs:** Script #1 (`1-Click Apply Control Fixes.bat`) + Launch API flag (`-dx12` / `-dx11`) + CFG Off (Step 1 of Script #3 for DX12 stutters).
> * **Required ONLY on Intel Hybrid P+E CPUs (`12th Gen–Core Ultra`):** The `/affinity <HEX> %command%` string (the toolkit automatically omits `/affinity` on AMD Ryzen & older Intel CPUs!).
> * **Recommended Optional Tweaks (Script #3 prompts `[Y/N]`):** Enable **MPO Fix** if you hit black screens (`1b8`), **10s TDR Guard + GameDVR Off + Defender/CFA Guard** for 1+ hour sessions/recording, **Audio Injector Pause** only if `Nahimic` or `ASUS Sonic Studio` is detected, and turn **Steam Overlay OFF** only when recording with another overlay (`NVIDIA Alt+Z` / Discord / AMD).

To undo all changes completely at any time, double-click **`2-Restore Original Settings.bat`**.

---

## Root Causes & Fixes Solved (Summary)

> For a complete internal breakdown of engine enums, Windows subsystems, and DLL mechanisms, read **[what really cause of this and what are fixed.txt](what%20really%20cause%20of%20this%20and%20what%20are%20fixed.txt)** and **[CONTROL_ENGINE_KNOWLEDGE_BASE.md](CONTROL_ENGINE_KNOWLEDGE_BASE.md)**.

| Symptom | Internal Root Cause | How `control_mod_fixes_everything` Fixes It |
| :--- | :--- | :--- |
| **Type A: Full black screen while audio plays** | Fullscreen mode (`m_eWindowMode: 2`) + `m_eAllowHDR: 1` forced on SDR screens + Windows **MPO** composition / hybrid laptop display switching (`LiveKernelEvent 1b8`) + dual overlay hooks (`CoherentGTCore.dll`). | Switches to **Borderless (`1`)**, matches **`m_eAllowHDR`** strictly to Windows HDR state (`0` on SDR), provides **MPO fix (`OverlayTestMode=5`)**, and guides single-overlay isolation. |
| **Type B: 3D scene black while HUD & white outlines stay visible** | Northlight **Volumetric Fog `NaN` / `Inf` propagation** (`volumetriclight.obj` / `deferredlight_volume.obj`, often seen in *The Foundation* / *Maintenance*) blanks the shaded 3D buffer while UI/wireframes draw afterward unaffected. | Instant zero-restart fix: **`ESC → Options → Display → toggle Volumetric Lighting`** (or toggle resolution) to flush the fog buffer. Keep GPU at stock clocks, or drop `m_eVolumeLightQuality: 0` if persistent. |
| **Blurry / muddy textures after fast travel (unreadable puzzles & signs)** | Stock Low zeroes `m_eTextureResolution`/`m_eLodDetail`. Worse, in **DX12 (`renderer_rmdwin10_f.dll`)**, if free DXGI VRAM dips `<64 MB` during fast travel or capture, the engine runs a **one-way pool collapse down to `~100 MB`** and ramps mip blur to **`10.0` mips** permanently until you change Texture Resolution! | **`v1.8.2` `ControlTexturePoolGuard v1.1.2` (`iphlpapi.dll`, zero ReShade)** locks a safe VRAM-scaled floor (`1024`/`1536`/`2048`/`3072 MB`, auto-`1024` on `<=9 GB` RAM), safely rotates `.prev.log`, avoids loader-lock shutdown hangs, and logs `(+X MB OVER BUDGET)` warnings — **zero EXE/DLL edits**, full source in `src/`. *(On 6 GB RT or 8 GB RAM PCs with hitches, set `MinPoolMB=1024` or `1280`.)* |
| **Ghosting, bright/dark silhouette aura, hair fizzle & foggy edge halos** | `m_eVolumeLightQuality: 0` (coarse 3D fog grid) + `m_ePostProcessQuality: 0` (low-res edge filtering) + `720p` CNN disocclusion trails, **OR** sub-1440p Transformer hair-dither fizzle (`m_bDLSSLegacyModel: false` at `<1440p`), **OR** NVIDIA App Global **DLSS Override (`Latest` / Preset M)** oversharpening ringing + Film Grain / Motion Blur. | Uses **Medium Volumetrics (`1`)** + **High Post-Processing (`1`)** + **Ultra LOD (`2`)** + **High Shadow Filtering (`1`)**; auto-selects **83.3% (`1600x900` at 1080p) CNN (`m_bDLSSLegacyModel: true`)** at 1080p (zero hair fizzle) and native **Transformer (`false`)** at 1440p/4K (`>=7.5 GB`); disables Grain/Blur/DoF and checks NVIDIA DLSS Override. |
| **DX12 micro-stutters, long-session `0x887A0006` & combat hitches** | Windows **Control Flow Guard (CFG)** validation overhead + default **2s TDR GPU timeout** during heavy physics/capture + Windows Defender real-time `.rmdp` scans + 120–240 Hz VSync step-down drops. | Disables **CFG** *strictly* for `Control_DX12.exe` / `Control_DX11.exe`, sets reversible **10s TDR Guard (`TdrDelay=10`)**, adds optional **Defender folder exclusion**, disables `GameDVR` / detects **Nahimic**, and disables in-game VSync (`m_eVSync: 0`). |
| **Random crashes on Intel Hybrid CPUs** | Northlight engine (`rl_rmdwin10_f.dll`) thread scheduling conflicts when Windows moves threads onto Efficiency (E) cores (*Ashtray Maze* / *Foundation*). | Uses Steam Launch Options (`cmd /c start "" /b /wait /affinity <HEX> %command% -dx12`) so your **original Steam shortcut** pins P-cores automatically with zero extra shortcuts (`launchers\` for Epic/GOG). |

---

## Hardware Tiers (Min Spec to High-End)

*Official Remedy PC Specs: Minimum GTX 780 / R9 280X / 8 GB RAM (DX11); Recommended GTX 1060 / 1660 / RX 580 / 16 GB RAM; Ray Tracing RTX 2060+.*

| Preset Name | Target Hardware | API | Key Settings |
| :--- | :--- | :--- | :--- |
| **`SmoothPerf_DX12`** | RTX Laptops & Desktops prioritizing **FPS, clean hair & zero ghosting** | `-dx12` | **83.3% DLSS (`1600x900` at 1080p, CNN)** / **75%+ (`1440p/4K`, Transformer on `>=7.5 GB`)**, **Medium Volumetrics (`1`) + High Post-Process (`1`) + Ultra LOD (`2`) + High Shadows (`1`)**, **Medium Textures (`<=6.5 GB`) / High Textures (`>=7.5 GB`)**, SSR Off, **Overlay Safe**. |
| **`SmoothPerf_DX11`** | Pure native frame-pacing (**GTX / AMD Radeon RX / RTX fallback**) | `-dx11` | **~5–10% higher native raster FPS** (no RT), **Zero DX12 texture bug**, High Textures (`>=5.5 GB`), **High Shadows (`1`) + Ultra LOD (`2`)**, SSR Off (`0`). |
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
  * **NVIDIA App Global DLSS Override Warning:** If you enabled **DLSS Override - Model Presets = Latest** globally in the NVIDIA App, `310.9.x` Preset M/L oversharpening can trigger black outlines around boulders and bright white auras around Jesse against volumetric mist. Keep **DLSS Override = Use the 3D application setting** for `Control_DX12.exe` (detected automatically by Menu `[5]`).
  * **RTX 40 / 50 Series (`4070–5090`):** Always cap FPS at or below monitor refresh rate (`60–240 FPS`) to prevent Northlight 300+ FPS physics/stutter anomalies.
  * **AMD Radeon (`RX 580–9070`) & Intel Arc (`A750/A770/B580`):** Menu `[5]` checks Windows **HAGS (`HwSchMode`)** — disable HAGS if AMD Adrenalin driver timeouts occur, verify **Resizable BAR (ReBAR)** is enabled in BIOS on Intel Arc for DX12, and prefer `-dx11` (`SmoothPerf_DX11`) if DX12 stutters or degrades textures.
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
