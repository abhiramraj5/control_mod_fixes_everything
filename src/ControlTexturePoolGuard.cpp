// ControlTexturePoolGuard — zero-ReShade, open-source DX12 texture pool floor guard for Control.
// Author : razzprime23 (MIT License)
// Credit : Root-cause disassembly & tweakable design adapted from Gabarsolon/texture-streaming-fixes (MIT License).
//
// Why this exists:
//   On Control v1.30+ (Build 0.0.518.2177) DX12, whenever free DXGI VRAM momentarily dips under
//   64 MB (for example during fast travel, sector streaming, or overlay capture), Remedy's
//   TextureResourceStreamManager::update() collapses "Texture Streaming:Target texture pool size MB"
//   down to ~100 MB (or negative) and NEVER grows it back until Texture Resolution is changed manually.
//   TextureResource::adjustMipBias() then pushes global mip bias up to 10.0, turning puzzle signs,
//   faces, and world surfaces into unreadable low-resolution clay textures.
//
// How it works (zero signatures, zero exe/dll patching, zero overlay hooks):
//   Asks rl_rmdwin10_f.dll's exported d::BaseTweakable::getTweakable() for the four streaming tweakables
//   by name, auto-sizes a safe VRAM floor from Windows' DXGI budget (or uses MinPoolMB from INI),
//   raises the floor above 100 MB, and disables the one-way shrink while the pool rests on the floor.
//   All field reads/writes go through ReadProcessMemory/WriteProcessMemory on GetCurrentProcess() for safety.

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <atomic>
#include <cstdarg>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cwchar>
#include <string>

#include "generated/iphlpapi_exports.h"

extern "C" {
void *g_iphlp_procs[kIphlpExportCount] = {};
}

namespace {

constexpr uintptr_t kTweakType = 0xA8;    // int32_t: 0=bool, 1=int, 2=float
constexpr uintptr_t kTweakChanged = 0xAC; // uint8_t: "changed by code" flag
constexpr uintptr_t kTweakValue = 0xB0;   // current value
constexpr uintptr_t kTweakMin = 0xB4;     // min value
constexpr uintptr_t kTweakMax = 0xB8;     // max value
constexpr int32_t kSnapMB = 64;
constexpr int32_t kNeverShrink = static_cast<int32_t>(0x80000000u); // INT32_MIN
constexpr uint64_t kMiB = 1024ull * 1024ull;

using get_tweakable_fn = void *(__cdecl *)(const char *);
using get_video_memory_fn = void(__cdecl *)(uint64_t &, uint64_t &);

struct Config {
    bool enabled = true;
    bool enable_in_dx11 = false;
    bool load_walkman_plugin = false; // Opt-in only: loads plugins\ControlWalkman.asi off worker thread
    bool log_extra_tweakables = true; // Logs real runtime values of lighting/streaming tweakables once
    int32_t min_pool_mb = -1; // -1 = Auto from DXGI budget, 0 = leave game untouched, >0 = explicit floor MB
    int32_t max_dropped_mips_player = 0; // -1 = leave game default, 0..4 = cap player mip drop (0 = sharpest)
    int32_t max_dropped_mips_chars = 0;  // -1 = leave game default, 0..4 = cap NPC mip drop (0 = sharpest)
    float max_tex_req_ms = 2.0f;         // -1 = leave game default (1.0 ms), 0.5..8.0 = request time budget
    float bias_limit = -1.0f; // -1 = leave game limit (10.0), >=0 = clamp max mip bias
    uint32_t poll_ms = 250;
    uint32_t log_interval_sec = 10;
};

struct Targets {
    uintptr_t pool = 0;     // "Texture Streaming:Target texture pool size MB" (int)
    uintptr_t min_pool = 0; // "Texture Streaming:Min Pool Size MB" (int)
    uintptr_t shrink = 0;   // "Texture Streaming:Reduce Pool Size After Free VRAM < MB" (int)
    uintptr_t bias = 0;     // "Texture Streaming:Mip adjust [Display]" (float)
};

HMODULE g_real_iphlp = nullptr;
HANDLE g_worker = nullptr;
HANDLE g_stop_event = nullptr;
std::atomic<bool> g_stopping{false};
CRITICAL_SECTION g_log_lock;
bool g_log_lock_init = false;
wchar_t g_ini_path[MAX_PATH] = {};
wchar_t g_log_path[MAX_PATH] = {};
wchar_t g_prev_log_path[MAX_PATH] = {};

void log_line(const char *fmt, ...) {
    if (!g_log_path[0] || !g_log_lock_init)
        return;
    char msg[512];
    va_list ap;
    va_start(ap, fmt);
    std::vsnprintf(msg, sizeof(msg), fmt, ap);
    va_end(ap);

    SYSTEMTIME st{};
    GetLocalTime(&st);
    char line[640];
    int n = std::snprintf(line, sizeof(line), "[%04u-%02u-%02u %02u:%02u:%02u] %s\r\n",
                          st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond, msg);
    if (n <= 0)
        return;

    EnterCriticalSection(&g_log_lock);
    HANDLE h = CreateFileW(g_log_path, FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE,
                           nullptr, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h != INVALID_HANDLE_VALUE) {
        DWORD written = 0;
        WriteFile(h, line, static_cast<DWORD>(n), &written, nullptr);
        CloseHandle(h);
    }
    LeaveCriticalSection(&g_log_lock);
}

template <typename T>
bool read_mem(uintptr_t addr, T &out) {
    if (addr < 0x10000)
        return false;
    SIZE_T got = 0;
    return ReadProcessMemory(GetCurrentProcess(), reinterpret_cast<LPCVOID>(addr), &out, sizeof(T), &got) &&
           got == sizeof(T);
}

template <typename T>
bool write_mem(uintptr_t addr, const T &val) {
    if (addr < 0x10000)
        return false;
    SIZE_T put = 0;
    return WriteProcessMemory(GetCurrentProcess(), reinterpret_cast<LPVOID>(addr), &val, sizeof(T), &put) &&
           put == sizeof(T);
}

bool set_tweakable_i32(uintptr_t obj, int32_t value) {
    uint8_t one = 1;
    return write_mem(obj + kTweakValue, value) && write_mem(obj + kTweakChanged, one);
}

bool set_tweakable_f32(uintptr_t obj, float value) {
    uint8_t one = 1;
    return write_mem(obj + kTweakValue, value) && write_mem(obj + kTweakChanged, one);
}

void log_and_apply_i32_tweak(get_tweakable_fn get_tweak, const char *name, int32_t desired, bool apply) {
    void *obj = get_tweak(name);
    if (!obj) {
        log_line("Tweakable '%s': not exposed at runtime", name);
        return;
    }
    uintptr_t addr = reinterpret_cast<uintptr_t>(obj);
    int32_t ty = -1, cur = 0, mn = 0, mx = 0;
    if (!read_mem(addr + kTweakType, ty) || ty != 1 ||
        !read_mem(addr + kTweakValue, cur) || !read_mem(addr + kTweakMin, mn) || !read_mem(addr + kTweakMax, mx)) {
        log_line("Tweakable '%s': type=%d (expected int)", name, ty);
        return;
    }
    if (apply && desired >= 0) {
        int32_t clamped = desired;
        if (mn <= mx) {
            if (clamped < mn) clamped = mn;
            if (clamped > mx) clamped = mx;
        }
        if (clamped != cur && set_tweakable_i32(addr, clamped)) {
            log_line("Tweakable '%s': %d -> %d [range %d..%d] (APPLIED)", name, cur, clamped, mn, mx);
            return;
        }
    }
    log_line("Tweakable '%s': val=%d [range %d..%d]", name, cur, mn, mx);
}

void log_and_apply_f32_tweak(get_tweakable_fn get_tweak, const char *name, float desired, bool apply) {
    void *obj = get_tweak(name);
    if (!obj) {
        log_line("Tweakable '%s': not exposed at runtime", name);
        return;
    }
    uintptr_t addr = reinterpret_cast<uintptr_t>(obj);
    int32_t ty = -1;
    float cur = 0.0f, mn = 0.0f, mx = 0.0f;
    if (!read_mem(addr + kTweakType, ty) || ty != 2 ||
        !read_mem(addr + kTweakValue, cur) || !read_mem(addr + kTweakMin, mn) || !read_mem(addr + kTweakMax, mx)) {
        log_line("Tweakable '%s': type=%d (expected float)", name, ty);
        return;
    }
    if (apply && desired >= 0.0f) {
        float clamped = desired;
        if (mn <= mx) {
            if (clamped < mn) clamped = mn;
            if (clamped > mx) clamped = mx;
        }
        if (clamped != cur && set_tweakable_f32(addr, clamped)) {
            log_line("Tweakable '%s': %.3f -> %.3f [range %.3f..%.3f] (APPLIED)",
                     name, static_cast<double>(cur), static_cast<double>(clamped),
                     static_cast<double>(mn), static_cast<double>(mx));
            return;
        }
    }
    log_line("Tweakable '%s': val=%.3f [range %.3f..%.3f]",
             name, static_cast<double>(cur), static_cast<double>(mn), static_cast<double>(mx));
}

void log_bool_tweak(get_tweakable_fn get_tweak, const char *name) {
    void *obj = get_tweak(name);
    if (!obj) {
        log_line("Tweakable '%s': not exposed at runtime", name);
        return;
    }
    uintptr_t addr = reinterpret_cast<uintptr_t>(obj);
    int32_t ty = -1;
    uint8_t val = 0;
    if (read_mem(addr + kTweakType, ty) && ty == 0 && read_mem(addr + kTweakValue, val))
        log_line("Tweakable '%s': bool=%u", name, val);
    else
        log_line("Tweakable '%s': type=%d (expected bool)", name, ty);
}

void init_paths() {
    wchar_t exe_path[MAX_PATH] = {};
    DWORD len = GetModuleFileNameW(nullptr, exe_path, MAX_PATH);
    if (len == 0 || len >= MAX_PATH)
        return;
    wchar_t *slash = std::wcsrchr(exe_path, L'\\');
    if (slash)
        *(slash + 1) = L'\0';
    std::swprintf(g_ini_path, MAX_PATH, L"%lsControlTexturePoolGuard.ini", exe_path);
    std::swprintf(g_log_path, MAX_PATH, L"%lsControlTexturePoolGuard.log", exe_path);
    std::swprintf(g_prev_log_path, MAX_PATH, L"%lsControlTexturePoolGuard.prev.log", exe_path);
}

void write_default_ini() {
    if (GetFileAttributesW(g_ini_path) != INVALID_FILE_ATTRIBUTES)
        return;
    const char *text =
        "; ControlTexturePoolGuard settings (razzprime23, MIT License)\r\n"
        "; Root-cause tweakable discovery credited to Gabarsolon/texture-streaming-fixes (MIT License).\r\n"
        "[PoolGuard]\r\n"
        "Enabled=1\r\n"
        "; MinPoolMB: -1 = Auto from DXGI VRAM budget (recommended: 4GB->1024, 6GB->1536, 8GB->2048, 12GB+->3072)\r\n"
        ";             0 = Leave game's default 100 MB minimum untouched\r\n"
        ";          >256 = Custom pool floor in MB (e.g. 1536 or 2048)\r\n"
        "MinPoolMB=-1\r\n"
        "; BiasLimit: -1 = Leave game's default blur limit (10.0 mips)\r\n"
        ";            0.0..4.0 = Cap max mip blur (0.0 = force crispest text, may stutter if VRAM overflows)\r\n"
        "BiasLimit=-1\r\n"
        "; EnableInDX11: 0 = Off (DX11 never shrinks its texture pool), 1 = Also lift DX11 pool floor\r\n"
        "EnableInDX11=0\r\n"
        "; LoadWalkmanPlugin: 0 = Off (default), 1 = Load optional plugins\\ControlWalkman.asi\r\n"
        "LoadWalkmanPlugin=0\r\n"
        "; Northlight clarity & streaming tweaks (-1 = leave game default)\r\n"
        "MaxDroppedMipsPlayer=0\r\n"
        "MaxDroppedMipsCharacters=0\r\n"
        "MaxTexReqMs=2.0\r\n"
        "; LogExtraTweakables: 1 = Log live runtime lighting/streaming tweakable values once\r\n"
        "LogExtraTweakables=1\r\n"
        "PollMs=250\r\n"
        "LogIntervalSec=10\r\n";
    HANDLE h = CreateFileW(g_ini_path, GENERIC_WRITE, FILE_SHARE_READ, nullptr, CREATE_NEW,
                           FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h != INVALID_HANDLE_VALUE) {
        DWORD written = 0;
        WriteFile(h, text, static_cast<DWORD>(std::strlen(text)), &written, nullptr);
        CloseHandle(h);
    }
}

Config load_config() {
    Config c;
    write_default_ini();
    c.enabled = GetPrivateProfileIntW(L"PoolGuard", L"Enabled", 1, g_ini_path) != 0;
    c.enable_in_dx11 = GetPrivateProfileIntW(L"PoolGuard", L"EnableInDX11", 0, g_ini_path) != 0;
    c.load_walkman_plugin = GetPrivateProfileIntW(L"PoolGuard", L"LoadWalkmanPlugin", 0, g_ini_path) != 0;
    c.log_extra_tweakables = GetPrivateProfileIntW(L"PoolGuard", L"LogExtraTweakables", 1, g_ini_path) != 0;
    c.min_pool_mb = static_cast<int32_t>(GetPrivateProfileIntW(L"PoolGuard", L"MinPoolMB", -1, g_ini_path));
    if (c.min_pool_mb < -1)
        c.min_pool_mb = -1;
    else if (c.min_pool_mb > 0 && c.min_pool_mb < 256)
        c.min_pool_mb = 256;
    c.max_dropped_mips_player = static_cast<int32_t>(GetPrivateProfileIntW(L"PoolGuard", L"MaxDroppedMipsPlayer", 0, g_ini_path));
    if (c.max_dropped_mips_player < -1) c.max_dropped_mips_player = -1;
    else if (c.max_dropped_mips_player > 8) c.max_dropped_mips_player = 8;
    c.max_dropped_mips_chars = static_cast<int32_t>(GetPrivateProfileIntW(L"PoolGuard", L"MaxDroppedMipsCharacters", 0, g_ini_path));
    if (c.max_dropped_mips_chars < -1) c.max_dropped_mips_chars = -1;
    else if (c.max_dropped_mips_chars > 8) c.max_dropped_mips_chars = 8;
    wchar_t req_buf[64] = {};
    GetPrivateProfileStringW(L"PoolGuard", L"MaxTexReqMs", L"2.0", req_buf, 64, g_ini_path);
    wchar_t *req_end = nullptr;
    double req_ms = std::wcstod(req_buf, &req_end);
    if (req_end != req_buf) {
        if (req_ms < 0.0) c.max_tex_req_ms = -1.0f;
        else c.max_tex_req_ms = static_cast<float>(req_ms < 0.5 ? 0.5 : (req_ms > 8.0 ? 8.0 : req_ms));
    }
    wchar_t buf[64] = {};
    GetPrivateProfileStringW(L"PoolGuard", L"BiasLimit", L"-1", buf, 64, g_ini_path);
    wchar_t *endp = nullptr;
    double bias = std::wcstod(buf, &endp);
    if (endp != buf && bias >= -1.0 && bias <= 10.0)
        c.bias_limit = static_cast<float>(bias);
    int poll = GetPrivateProfileIntW(L"PoolGuard", L"PollMs", 250, g_ini_path);
    c.poll_ms = static_cast<uint32_t>(poll < 50 ? 50 : (poll > 2000 ? 2000 : poll));
    int log_sec = GetPrivateProfileIntW(L"PoolGuard", L"LogIntervalSec", 10, g_ini_path);
    c.log_interval_sec = static_cast<uint32_t>(log_sec < 0 ? 0 : (log_sec > 300 ? 300 : log_sec));
    return c;
}

int32_t auto_floor_from_budget(uint64_t budget_bytes) {
    uint64_t mb = budget_bytes / kMiB;
    if (mb >= 10000) return 3072; // 12 GB+ cards
    if (mb >= 6500)  return 2048; // 8 GB cards
    if (mb >= 4500)  return 1536; // 6 GB cards (prevents 100 MB clay collapse while keeping RT-off headroom)
    if (mb >= 3000)  return 1024; // 4 GB cards
    return 768;                   // 3 GB min-spec fallback
}

// Reads true 64-bit dedicated VRAM from Windows display class registry (zero GPU wake-up / zero DXGI deadlock).
uint64_t read_registry_max_vram_bytes() {
    HKEY root = nullptr;
    if (RegOpenKeyExW(HKEY_LOCAL_MACHINE,
                      L"SYSTEM\\CurrentControlSet\\Control\\Class\\{4d36e968-e325-11ce-bfc1-08002be10318}",
                      0, KEY_READ, &root) != ERROR_SUCCESS) {
        return 0;
    }
    uint64_t best = 0;
    for (DWORD i = 0; i < 32; ++i) {
        wchar_t sub[64] = {};
        DWORD sub_len = 64;
        if (RegEnumKeyExW(root, i, sub, &sub_len, nullptr, nullptr, nullptr, nullptr) != ERROR_SUCCESS)
            break;
        if (sub_len != 4 || sub[0] < L'0' || sub[0] > L'9')
            continue;
        HKEY sk = nullptr;
        if (RegOpenKeyExW(root, sub, 0, KEY_READ, &sk) != ERROR_SUCCESS)
            continue;
        uint64_t mem = 0;
        DWORD mem_sz = sizeof(mem);
        DWORD mem_ty = 0;
        if (RegQueryValueExW(sk, L"HardwareInformation.qwMemorySize", nullptr, &mem_ty,
                             reinterpret_cast<LPBYTE>(&mem), &mem_sz) == ERROR_SUCCESS &&
            (mem_ty == REG_QWORD || (mem_ty == REG_BINARY && mem_sz == sizeof(uint64_t))) &&
            mem > best) {
            best = mem;
        }
        RegCloseKey(sk);
    }
    RegCloseKey(root);
    return best;
}

int32_t auto_floor_from_dedicated_vram(uint64_t vram_bytes) {
    uint64_t mb = vram_bytes / kMiB;
    if (mb >= 11500) return 3072; // 12 GB+
    if (mb >= 7500)  return 2048; // 8 GB
    if (mb >= 5500)  return 1536; // 6 GB
    if (mb >= 3500)  return 1024; // 4 GB
    return 768;
}

bool locate_targets(get_tweakable_fn get_tweak, Targets &t) {
    const struct {
        const char *name;
        uintptr_t *slot;
        int32_t want_type;
    } items[] = {
        {"Texture Streaming:Target texture pool size MB", &t.pool, 1},
        {"Texture Streaming:Min Pool Size MB", &t.min_pool, 1},
        {"Texture Streaming:Reduce Pool Size After Free VRAM < MB", &t.shrink, 1},
        {"Texture Streaming:Mip adjust [Display]", &t.bias, 2},
    };
    for (const auto &it : items) {
        void *obj = get_tweak(it.name);
        if (!obj)
            return false;
        uintptr_t addr = reinterpret_cast<uintptr_t>(obj);
        int32_t ty = -1;
        if (!read_mem(addr + kTweakType, ty) || ty != it.want_type) {
            log_line("ERROR: tweakable '%s' type mismatch (%d != %d); aborting.", it.name, ty, it.want_type);
            return false;
        }
        *it.slot = addr;
    }

    int32_t pool = 0, min_pool = 0;
    float bias_max = 0.0f;
    if (!read_mem(t.pool + kTweakValue, pool) || !read_mem(t.min_pool + kTweakValue, min_pool) ||
        !read_mem(t.bias + kTweakMax, bias_max))
        return false;
    if (pool < -65536 || pool > 65536 || min_pool < 1 || min_pool > 65536 ||
        !(bias_max >= 0.0f && bias_max <= 100.0f)) {
        log_line("ERROR: unexpected initial values (pool=%d, min=%d, bias_max=%.2f); aborting.",
                 pool, min_pool, static_cast<double>(bias_max));
        return false;
    }
    return true;
}

void maybe_load_walkman_plugin() {
    wchar_t dir[MAX_PATH] = {};
    GetModuleFileNameW(nullptr, dir, MAX_PATH);
    wchar_t *slash = std::wcsrchr(dir, L'\\');
    if (!slash)
        return;
    slash[1] = L'\0';
    wchar_t asi_path[MAX_PATH] = {};
    std::swprintf(asi_path, MAX_PATH, L"%lsplugins\\ControlWalkman.asi", dir);
    DWORD attr = GetFileAttributesW(asi_path);
    if (attr == INVALID_FILE_ATTRIBUTES || (attr & FILE_ATTRIBUTE_DIRECTORY)) {
        log_line("LoadWalkmanPlugin=1, but plugins\\ControlWalkman.asi not found; skipping.");
        return;
    }
    HMODULE mod = LoadLibraryW(asi_path);
    if (mod) {
        log_line("Loaded optional plugin: plugins\\ControlWalkman.asi (base=0x%p)", static_cast<void *>(mod));
    } else {
        log_line("WARNING: Failed to load plugins\\ControlWalkman.asi (err=%lu)", GetLastError());
    }
}

DWORD WINAPI worker_main(LPVOID) {
    wchar_t exe_path[MAX_PATH] = {};
    GetModuleFileNameW(nullptr, exe_path, MAX_PATH);
    const wchar_t *exe_name = std::wcsrchr(exe_path, L'\\');
    exe_name = exe_name ? exe_name + 1 : exe_path;

    const bool is_dx12 = _wcsicmp(exe_name, L"Control_DX12.exe") == 0;
    const bool is_dx11 = _wcsicmp(exe_name, L"Control_DX11.exe") == 0;
    if (!is_dx12 && !is_dx11)
        return 0;

    init_paths();
    if (g_log_path[0] && g_prev_log_path[0] && GetFileAttributesW(g_log_path) != INVALID_FILE_ATTRIBUTES) {
        MoveFileExW(g_log_path, g_prev_log_path, MOVEFILE_REPLACE_EXISTING);
    }
    Config cfg = load_config();
    log_line("ControlTexturePoolGuard v1.3.0 attached to %ls (Enabled=%d MinPoolMB=%d BiasLimit=%.2f DropPlayer=%d DropChars=%d ReqMs=%.1f EnableInDX11=%d LoadWalkmanPlugin=%d)",
             exe_name, cfg.enabled ? 1 : 0, cfg.min_pool_mb, static_cast<double>(cfg.bias_limit),
             cfg.max_dropped_mips_player, cfg.max_dropped_mips_chars, static_cast<double>(cfg.max_tex_req_ms),
             cfg.enable_in_dx11 ? 1 : 0, cfg.load_walkman_plugin ? 1 : 0);

    // Safely load optional ControlWalkman.asi off DllMain (works on both DX12 and DX11 if opted in).
    if (cfg.load_walkman_plugin && !g_stopping.load()) {
        maybe_load_walkman_plugin();
    }

    if (!cfg.enabled) {
        log_line("Disabled via ControlTexturePoolGuard.ini; exiting cleanly.");
        return 0;
    }
    if (is_dx11 && !cfg.enable_in_dx11) {
        log_line("DX11 detected (no DX12 texture pool shrink bug). Leaving DX11 defaults untouched.");
        return 0;
    }

    const wchar_t *rl_name = is_dx11 ? L"rl_rmdwin7_f.dll" : L"rl_rmdwin10_f.dll";
    const wchar_t *d3d_name = is_dx11 ? L"d3d_rmdwin7_f.dll" : L"d3d_rmdwin10_f.dll";
    const wchar_t *rend_name = is_dx11 ? L"renderer_rmdwin7_f.dll" : L"renderer_rmdwin10_f.dll";

    // Wait cleanly for Control's rl + renderer DLLs to finish loading
    HMODULE rl_mod = nullptr;
    HMODULE rend_mod = nullptr;
    for (int i = 0; i < 120 && !g_stopping.load(); ++i) {
        rl_mod = GetModuleHandleW(rl_name);
        rend_mod = GetModuleHandleW(rend_name);
        if (rl_mod && rend_mod)
            break;
        if (WaitForSingleObject(g_stop_event, 250) == WAIT_OBJECT_0)
            return 0;
    }
    if (!rl_mod || !rend_mod || g_stopping.load()) {
        log_line("Game modules not loaded in time; exiting.");
        return 0;
    }

    auto get_tweak = reinterpret_cast<get_tweakable_fn>(
        GetProcAddress(rl_mod, "?getTweakable@BaseTweakable@d@@SAPEAV12@PEBD@Z"));
    HMODULE d3d_mod = GetModuleHandleW(d3d_name);
    auto get_vram = d3d_mod
                        ? reinterpret_cast<get_video_memory_fn>(
                              GetProcAddress(d3d_mod, "?getVideoMemory@DeviceUtil@d3d@@SAXAEA_K0@Z"))
                        : nullptr;
    auto missing_mips_ptr = reinterpret_cast<uintptr_t>(
        GetProcAddress(rend_mod, "?sm_iNumMissingMips@TextureResource@rend@@0U?$atomic@H@std@@A"));
    auto heap_below_limit_ptr = reinterpret_cast<uintptr_t>(
        GetProcAddress(rend_mod, "?sm_bHeapBelowLimit@TextureResource@rend@@0_NA"));

    if (!get_tweak) {
        log_line("ERROR: d::BaseTweakable::getTweakable export not found in %ls.", rl_name);
        return 0;
    }

    Targets t{};
    bool found = false;
    for (int i = 0; i < 80 && !g_stopping.load(); ++i) {
        if (locate_targets(get_tweak, t)) {
            found = true;
            break;
        }
        if (WaitForSingleObject(g_stop_event, 250) == WAIT_OBJECT_0)
            return 0;
    }
    if (!found || g_stopping.load()) {
        log_line("ERROR: texture streaming tweakables not located; doing nothing.");
        return 0;
    }

    int32_t game_min = 0, game_shrink = 0, orig_pool = 0;
    float game_bias_max = 10.0f;
    read_mem(t.pool + kTweakValue, orig_pool);
    read_mem(t.min_pool + kTweakValue, game_min);
    read_mem(t.shrink + kTweakValue, game_shrink);
    read_mem(t.bias + kTweakMax, game_bias_max);

    log_line("Located tweakables via %ls (pool=%d MB, min=%d MB, shrink_below=%d MB, bias_max=%.2f)",
             rl_name, orig_pool, game_min, game_shrink, static_cast<double>(game_bias_max));

    // Resolve floor MB (auto from dedicated VRAM initially, then refine once DXGI budget is active)
    int32_t active_floor = game_min;
    bool budget_refined = false;
    if (cfg.min_pool_mb > 0) {
        active_floor = cfg.min_pool_mb;
        budget_refined = true;
        log_line("Using explicit INI MinPoolMB=%d MB.", active_floor);
    } else if (cfg.min_pool_mb == -1) {
        uint64_t vram = read_registry_max_vram_bytes();
        if (vram > 0) {
            active_floor = auto_floor_from_dedicated_vram(vram);
            log_line("Auto floor from dedicated VRAM (%llu MB): %d MB (will verify against DXGI budget when renderer starts).",
                     static_cast<unsigned long long>(vram / kMiB), active_floor);
        } else {
            active_floor = 1536;
            log_line("Auto floor fallback: %d MB (registry VRAM query returned 0).", active_floor);
        }
    } else {
        budget_refined = true;
        log_line("MinPoolMB=0 -> leaving game's minimum (%d MB) untouched.", game_min);
    }

    int32_t last_pool = orig_pool;
    int32_t logged_floor = -1, logged_pool = -1;
    float logged_bias = -1.0f;
    bool logged_vol_blur = false;
    bool applied_extra_tweaks = false;
    uint32_t over_budget_streak = 0;
    bool over_budget_warned = false;
    DWORD last_stats_tick = GetTickCount();
    uintptr_t vol_blur_tw = reinterpret_cast<uintptr_t>(get_tweak("Volumetric Light:Enable Temporal Blur"));
    if (vol_blur_tw) {
        int32_t vb_ty = -1;
        if (!read_mem(vol_blur_tw + kTweakType, vb_ty) || vb_ty != 0)
            vol_blur_tw = 0;
    }

    while (!g_stopping.load()) {
        int32_t pool = 0, min_pool = 0, shrink = 0;
        float bias_max = 10.0f, bias_cur = 0.0f;
        uint8_t bias_changed = 0;

        if (read_mem(t.pool + kTweakValue, pool) && read_mem(t.min_pool + kTweakValue, min_pool) &&
            read_mem(t.shrink + kTweakValue, shrink) && read_mem(t.bias + kTweakMax, bias_max) &&
            read_mem(t.bias + kTweakValue, bias_cur) && read_mem(t.bias + kTweakChanged, bias_changed)) {

            // Once renderer has started (bias_changed != 0), refine Auto floor using DX12's real DXGI budget
            uint64_t vram_usage = 0, vram_budget = 0;
            bool vram_ok = false;
            if (!is_dx11 && bias_changed != 0 && get_vram) {
                get_vram(vram_usage, vram_budget);
                vram_ok = (vram_budget > 0);
                if (!budget_refined && cfg.min_pool_mb == -1 && vram_ok) {
                    int32_t refined = auto_floor_from_budget(vram_budget);
                    budget_refined = true;
                    if (refined != active_floor) {
                        log_line("Refined Auto floor from DXGI budget (%llu MB): %d -> %d MB.",
                                 static_cast<unsigned long long>(vram_budget / kMiB), active_floor, refined);
                        active_floor = refined;
                    } else {
                        log_line("Confirmed Auto floor %d MB against DXGI budget (%llu MB).",
                                 active_floor, static_cast<unsigned long long>(vram_budget / kMiB));
                    }
                }
            }

            const bool floor_on = (cfg.min_pool_mb != 0);
            const int32_t want_min = floor_on ? active_floor : game_min;
            int32_t want_pool = pool;
            int32_t want_shrink = game_shrink;

            if (floor_on && pool <= want_min + kSnapMB) {
                want_pool = want_min;
                want_shrink = kNeverShrink;
                if (last_pool > want_min + kSnapMB) {
                    log_line("INTERCEPTED shrink/low pool (%d -> %d MB). Holding pool at %d MB.",
                             last_pool, pool, want_min);
                }
            }
            last_pool = want_pool;

            bool changed = false;
            if (min_pool != want_min && set_tweakable_i32(t.min_pool, want_min))
                changed = true;
            if (shrink != want_shrink)
                set_tweakable_i32(t.shrink, want_shrink);
            if (pool != want_pool && set_tweakable_i32(t.pool, want_pool))
                changed = true;

            const float want_bias = (cfg.bias_limit >= 0.0f) ? cfg.bias_limit : game_bias_max;
            if (bias_max != want_bias && write_mem(t.bias + kTweakMax, want_bias))
                changed = true;

            if (changed && (want_min != logged_floor || want_pool != logged_pool || want_bias != logged_bias)) {
                logged_floor = want_min;
                logged_pool = want_pool;
                logged_bias = want_bias;
                log_line("Applied: floor=%d MB (game %d), pool=%d MB, shrink=%s, bias_limit=%.2f",
                         want_min, game_min, want_pool,
                         (want_shrink == kNeverShrink) ? "LOCKED_OFF" : "DEFAULT",
                         static_cast<double>(want_bias));
            }

            if (!logged_vol_blur && bias_changed != 0 && vol_blur_tw) {
                uint8_t vb = 0;
                if (read_mem(vol_blur_tw + kTweakValue, vb)) {
                    logged_vol_blur = true;
                    log_line("Volumetric Light:Enable Temporal Blur (runtime) = %u", vb);
                }
            }
            if (!applied_extra_tweaks && bias_changed != 0) {
                applied_extra_tweaks = true;
                log_and_apply_i32_tweak(get_tweak, "Texture Streaming:Max Dropped Mips (Player)",
                                        cfg.max_dropped_mips_player, cfg.max_dropped_mips_player >= 0);
                log_and_apply_i32_tweak(get_tweak, "Texture Streaming:Max Dropped Mips (Characters)",
                                        cfg.max_dropped_mips_chars, cfg.max_dropped_mips_chars >= 0);
                log_and_apply_f32_tweak(get_tweak, "Texture Streaming:Max texture request time per update (ms)",
                                        cfg.max_tex_req_ms, cfg.max_tex_req_ms >= 0.0f);
                if (cfg.log_extra_tweakables) {
                    log_and_apply_i32_tweak(get_tweak, "Texture Streaming:Update Slices", -1, false);
                    log_and_apply_i32_tweak(get_tweak, "Texture Streaming:Mip adjust:High water MB", -1, false);
                    log_and_apply_i32_tweak(get_tweak, "Texture Streaming:Mip adjust:Low water MB", -1, false);
                    log_bool_tweak(get_tweak, "Texture Streaming:Perform update async");
                    log_and_apply_f32_tweak(get_tweak, "Volumetric Light:Min Temporal Blur", -1.0f, false);
                    log_and_apply_f32_tweak(get_tweak, "Volumetric Light:Max Temporal Blur", -1.0f, false);
                    log_and_apply_f32_tweak(get_tweak, "Bloom:Max Luminance", -1.0f, false);
                    log_and_apply_f32_tweak(get_tweak, "SSR:Clamp luminance", -1.0f, false);
                }
            }

            if (cfg.log_interval_sec > 0 &&
                (GetTickCount() - last_stats_tick) >= (cfg.log_interval_sec * 1000u)) {
                last_stats_tick = GetTickCount();
                int32_t missing_mips = -1;
                uint8_t has_room = 0;
                bool has_missing = missing_mips_ptr && read_mem(missing_mips_ptr, missing_mips);
                bool has_room_ok = heap_below_limit_ptr && read_mem(heap_below_limit_ptr, has_room);
                if (vram_ok) {
                    char over_buf[48] = "";
                    if (vram_usage > vram_budget) {
                        std::snprintf(over_buf, sizeof(over_buf), " (+%llu MB OVER BUDGET)",
                                      static_cast<unsigned long long>((vram_usage - vram_budget) / kMiB));
                        over_budget_streak += cfg.log_interval_sec;
                        if (over_budget_streak >= 30u && !over_budget_warned) {
                            over_budget_warned = true;
                            log_line("TIP: VRAM stayed over DXGI budget for >=30s; if paging stutters occur, lower MinPoolMB to 1280 or 1024 in ControlTexturePoolGuard.ini.");
                        }
                    } else {
                        over_budget_streak = 0;
                    }
                    log_line("Stats: pool=%d MB [min=%d%s] | bias=%.2f mips%s | VRAM=%llu/%llu MB%s",
                             want_pool, want_min,
                             has_room_ok ? (has_room ? ", room" : ", full") : "",
                             static_cast<double>(bias_cur),
                             has_missing ? (" | missing=" + std::to_string(missing_mips)).c_str() : "",
                             static_cast<unsigned long long>(vram_usage / kMiB),
                             static_cast<unsigned long long>(vram_budget / kMiB),
                             over_buf);
                } else {
                    log_line("Stats: pool=%d MB [min=%d] | bias=%.2f mips | renderer_active=%d",
                             want_pool, want_min, static_cast<double>(bias_cur), bias_changed ? 1 : 0);
                }
            }
        }

        if (WaitForSingleObject(g_stop_event, cfg.poll_ms) == WAIT_OBJECT_0)
            break;
    }

    log_line("ControlTexturePoolGuard stopping cleanly.");
    return 0;
}

bool load_real_iphlpapi() {
    wchar_t sys_dir[MAX_PATH] = {};
    UINT len = GetSystemDirectoryW(sys_dir, MAX_PATH);
    if (len == 0 || len >= MAX_PATH - 20)
        return false;
    std::wcscat(sys_dir, L"\\iphlpapi.dll");
    g_real_iphlp = LoadLibraryW(sys_dir);
    if (!g_real_iphlp)
        return false;
    for (std::size_t i = 0; i < kIphlpExportCount; ++i) {
        g_iphlp_procs[i] = reinterpret_cast<void *>(GetProcAddress(g_real_iphlp, kIphlpExportNames[i]));
    }
    return true;
}

} // namespace

BOOL WINAPI DllMain(HINSTANCE hinst, DWORD reason, LPVOID lpvReserved) {
    if (reason == DLL_PROCESS_ATTACH) {
        DisableThreadLibraryCalls(hinst);
        if (!load_real_iphlpapi())
            return FALSE;
        InitializeCriticalSection(&g_log_lock);
        g_log_lock_init = true;
        g_stop_event = CreateEventW(nullptr, TRUE, FALSE, nullptr);
        g_worker = CreateThread(nullptr, 0, worker_main, nullptr, 0, nullptr);
    } else if (reason == DLL_PROCESS_DETACH) {
        g_stopping.store(true);
        if (g_stop_event)
            SetEvent(g_stop_event);
        // Only join worker and destroy synchronization primitives on explicit FreeLibrary (lpvReserved == nullptr).
        // During process termination Windows may hold the loader lock or have already terminated worker threads.
        if (lpvReserved == nullptr) {
            if (g_worker) {
                WaitForSingleObject(g_worker, 1500);
                CloseHandle(g_worker);
                g_worker = nullptr;
            }
            if (g_stop_event) {
                CloseHandle(g_stop_event);
                g_stop_event = nullptr;
            }
            if (g_log_lock_init) {
                DeleteCriticalSection(&g_log_lock);
                g_log_lock_init = false;
            }
        }
    }
    return TRUE;
}
