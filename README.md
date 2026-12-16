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
   * **Hardware-Aware Audit:** Automatically detects **true 64-bit GPU VRAM**, **DPI-independent physical display resolution & refresh rate (Hz)**, **Windows HDR state**, and **Intel hybrid P-cores vs E-cores**.
   * **Preset Selection:** Pick **`[1] Smooth Playback & Max FPS`** (recommended for laptops, overlay recording, and stutter-free gameplay) or choose Pure DX11, Balanced, High/RT, or any exact preset manually.
   * **Automatic Backups:** Saves a permanent backup of your original `renderer.ini` in `backups\` and `<GameFolder>\_control_fixes_backups\` before making any changes.
   * **P-Core Affinity Launchers:** Generates clean launchers (`launchers\` + optional Desktop shortcuts) that automatically pin Intel hybrid CPUs to Performance cores.
3. **Recommended for DX12 & Display Stability:** Double-click **`3-Apply Windows Stability Tweaks (Admin).bat`** to:
   * Disable **Control Flow Guard (CFG)** strictly for `Control_DX12.exe` and `Control_DX11.exe` (does *not* weaken OS-wide CFG).
   * Optionally disable **Windows Multiplane Overlay (MPO)** (`OverlayTestMode = 5`) to eliminate `LiveKernelEvent 1b8` display blackouts on affected Windows 10/11 setups.
4. **In Steam / Launcher:** Right-click *Control Ultimate Edition* → **Properties → General → Launch Options**, and enter **`-dx12`** (or **`-dx11`** for min-spec / non-RTX / DX11 fallback) as printed by the toolkit.

To undo all changes completely at any time, double-click **`2-Restore Original Settings.bat`**.

---

## Root Causes & Fixes Solved (Summary)

> For a complete internal breakdown of engine enums, Windows subsystems, and DLL mechanisms, read **[what really cause of this and what are fixed.txt](what%20really%20cause%20of%20this%20and%20what%20are%20fixed.txt)**.

| Symptom | Internal Root Cause | How `control_mod_fixes_everything` Fixes It |
| :--- | :--- | :--- |
| **Black screen while audio keeps playing** | Fullscreen mode (`m_eWindowMode: 2`) + `m_eAllowHDR: 1` forced on SDR screens + Windows **MPO** composition / hybrid laptop display switching (`LiveKernelEvent 1b8`) + dual overlay hooks (`CoherentGTCore.dll`). | Switches to **Borderless (`1`)**, matches **`m_eAllowHDR`** strictly to Windows HDR state (`0` on SDR), provides **MPO fix (`OverlayTestMode=5`)**, and guides single-overlay isolation. |
| **Blurry / muddy textures on Low or DX12** | Stock Low preset zeroes `m_eTextureResolution`, `m_eLodDetail`, and `m_eTextureFilteringQuality`. Meanwhile, **DX12** on 4–6 GB VRAM collapses its texture streaming pool if pushed to High/Ultra. | Uses balanced presets instead of broken `0`s: **Medium (`1`) Textures + 16x-tier filtering (`2`) on 6 GB DX12** (prevents VRAM pool collapse) or **High (`2`) on DX11**. |
| **Ghosting, bright/dark silhouette aura & foggy edge halos** | `m_eVolumeLightQuality: 0` (coarse 3D fog grid) + `m_ePostProcessQuality: 0` (low-res edge filtering) + `720p` CNN DLSS disocclusion trails + NVIDIA App Global **DLSS Override (`Latest` / Preset M)** oversharpening ringing + Film Grain / Motion Blur. | Uses **Medium Volumetrics (`1`)** + **High Post-Processing (`1`)**, raises RTX DLSS render scale to **75% (`1440x810` at 1080p)** with Control's native Transformer **Preset K** (`m_bDLSSLegacyModel: false`), disables Grain/Blur/DoF, and warns if Global NVIDIA DLSS Override is active. |
| **DX12 micro-stutters & combat hitches** | Windows **Control Flow Guard (CFG)** validation overhead on `Control_DX12.exe` + 120–240 Hz VSync step-down drops (`144 → 72 → 48 FPS`). | Disables **CFG** *strictly* for `Control_DX12.exe` & `Control_DX11.exe`; disables in-game VSync (`m_eVSync: 0`) so you can cap cleanly in your GPU driver. |
| **Random crashes on Intel Hybrid CPUs** | Northlight engine (`rl_rmdwin10_f.dll`) thread scheduling conflicts when Windows moves threads onto Efficiency (E) cores. | Included launchers query Win32 CPU topology dynamically and apply **P-Core-only Processor Affinity** automatically on launch. |

---

## Hardware Tiers (Min Spec to High-End)

*Official Remedy PC Specs: Minimum GTX 780 / R9 280X / 8 GB RAM (DX11); Recommended GTX 1060 / 1660 / RX 580 / 16 GB RAM; Ray Tracing RTX 2060+.*

| Preset Name | Target Hardware | API | Key Settings |
| :--- | :--- | :--- | :--- |
| **`SmoothPerf_DX12`** | RTX Laptops & Desktops prioritizing **FPS & smoothness** | `-dx12` | **75% DLSS Transformer (`1440x810` at 1080p)**, **Medium Volumetrics (`1`) + High Post-Process (`1`)** (no silhouette aura), **Medium/High Textures**, Low shadows/SSR, **Overlay Safe**. |
| **`SmoothPerf_DX11`** | Pure native frame-pacing (**GTX / AMD Radeon RX / RTX fallback**) | `-dx11` | **~5–10% higher native raster FPS** (no RT), **Zero DX12 texture bug**, High Textures (`>=5.5 GB`), SSR Off (`0`). |
| **`MinSpec4GB_DX11`** | 3–4 GB VRAM (`GTX 780 / 1050 Ti / 1650 / R9 280X`) | `-dx11` | Medium Textures (`1`), scaled render resolution (`75–85%`), SSR Off (`0`), Low shadows/volumetrics. |
| **`Balanced6GB_DX12`** | 6 GB RTX (`RTX 2060 / 3050 6 GB / 3060 Laptop`) | `-dx12` | **DLSS Quality**, **Medium Textures (`1`)** (avoids DX12 pool collapse), Medium lighting/volumetrics/SSR, RT Off. |
| **`VanillaSafe6GB_DX11`** | 6 GB Non-RTX or pure DX11 (`GTX 1660 / RX 5600 XT`) | `-dx11` | Native resolution, **High Textures (`2`)**, Medium LOD/Shadows/Volumetrics, SSR Off (`0`). |
| **`High8GB_DX12`** | 8 GB+ GPUs (`RTX 3060–5090 / RX 6700 XT+`) | `-dx12` | High/Ultra Textures, optimized Medium Volumetrics, DLSS Quality (auto Transformer on RTX 40/50 8GB+). *(Cap FPS <= monitor Hz on high-end cards!)* |
| **`HighRT8GB_DX12`** | 8 GB+ RTX desiring Ray Tracing | `-dx12` | High Textures, DLSS Quality, **RT Opaque Reflections only** (best RT quality-to-FPS ratio). |

---

## DirectX 11 vs DirectX 12 — Hardware Notes

* **When DX11 (`-dx11`) is better:**
  * Non-RTX GPUs (GTX, AMD Radeon, Intel Arc, 3–4 GB min-spec), or anyone prioritizing **100% immunity from the DX12 texture-pool bug**.
  * Runs **~5–10% faster in native raster** with steady frame pacing when Ray Tracing and DLSS are not needed.
* **When DX12 (`-dx12`) is better:**
  * **NVIDIA RTX GPUs (`20/30/40/50` series):** Unlocks **DLSS Super Resolution** (for example, rendering internally at `1440x810` `75%` and reconstructing cleanly to `1920x1080` via v1.30+ Transformer Preset K), reducing shading load by ~44% for cool temperatures, clean hair/silhouette edges in volumetric fog, and crisp anti-aliasing compared to DX11 TAA—provided RT stays off and Textures stay Medium on 6 GB cards.
  * **NVIDIA App Global DLSS Override Warning:** If you enabled **DLSS Override - Model Presets = Latest** globally in the NVIDIA App, `310.9.x` Preset M/L oversharpening can trigger black outlines around boulders and bright white auras around Jesse against volumetric mist. Keep **DLSS Override = Use the 3D application setting** (or **Preset K**) for `Control_DX12.exe`.
  * **RTX 40 / 50 Series (`4070–5090`):** Always cap FPS at or below monitor refresh rate (`60–144 FPS`) to prevent Northlight 300+ FPS physics/stutter anomalies.
  * **AMD Radeon (`RX 580–9070`):** Disable Windows **HAGS** if Adrenalin driver timeouts occur, and switch to `-dx11` if DX12 stutters or degrades textures.
  * **Intel Hybrid CPUs (`12th/13th/14th Gen / Core Ultra`):** Keep BIOS microcode updated and launch using the generated P-core launchers.

---

## Overlay & Long-Session Stability Checklist

1. **Single Overlay Rule:** Never stack **Steam Overlay + NVIDIA Overlay (`Alt+Z`) + Discord/RTSS** at the same time; competing hooks can crash `CoherentGTCore.dll` (`0xc0000005`). Disable Steam Overlay if using GPU recording overlays.
2. **Borderless (`1`) + Accurate HDR (`m_eAllowHDR`):** Already set by this pack so toggling overlays does not trigger display mode resets.
3. **GPU Driver Settings (`Control_DX12.exe` / `Control_DX11.exe`):**
   * **Max Frame Rate:** Cap cleanly (e.g., `60 FPS` for cool laptop temps / video recording headroom, or `<= monitor Hz`).
   * **Anisotropic Filtering:** `16x`.
   * **Power Management Mode:** *Prefer Maximum Performance* (per-game profile; keep laptops plugged into AC).
4. **Hybrid Laptops:** If `LiveKernelEvent 1b8` blackouts occur during **Automatic Display Switching**, switch display mode in your GPU driver/MUX to **Optimus** or **Dedicated GPU Only** and apply the Windows MPO fix (`OverlayTestMode = 5`).

---

## Why Legacy `tweakables.xml` (`4096 MB`) & Old DLL Loaders Are Excluded

* **Why `tweakables.xml` (`4096 MB`) hurts 4–6 GB GPUs:** Forcing `Target texture pool size MB = 4096` + `Min Pool Size MB = 2048` locks 4 GB of VRAM strictly for textures (starving framebuffers, shadow maps, and video encoders), while `ObjectScaleOverride = 3.0` + `Hierarchy LOD:Distance scale = 3.0` triples draw distance and spikes CPU/GPU heat.
* **Legacy DLL Loaders on v1.30+ (`0.0.518.2177`):** The March 2025 v1.30 update rewrote executables and shaders, breaking legacy `xinput1_4.dll` plugin loaders (`Control Plugin Loader`).
* **Optional DX12 High-Texture Streaming Fix (Advanced Users, 6–8 GB+ GPUs):** If you want **High/Ultra Textures or Ray Tracing in DX12** without texture degradation and do not rely on conflicting overlay hooks, search for **Gabarsolon's `ControlStreamingFix`** (`GitHub: Gabarsolon/texture-streaming-fixes` / Nexus Mods) with ReShade 6.x+ add-on support.

---

## Credits & Attribution

* **Author & Toolkit Engineering:** `razzprime23`
* **Community Research Credited:** PCGamingWiki contributors (Control Flow Guard DX12 stutter fix, Hybrid CPU P-core affinity research, DX11 SSR/DX12 texture pool findings) and Remedy's v1.30 PC documentation.
* **Steam Achievements:** 100% safe — `renderer.ini` configuration, launch flags, CFG/MPO Windows settings, and processor affinity do not disable achievements.
