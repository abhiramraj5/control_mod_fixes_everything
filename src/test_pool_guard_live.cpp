// Live offline verification of ControlTexturePoolGuard (iphlpapi.dll) against real Control DLLs.
// Must be compiled as Control_DX12.exe (or Control_DX11.exe) in a scratch directory alongside iphlpapi.dll.

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <cstdint>
#include <cstdio>
#include <string>

int wmain(int argc, wchar_t **argv) {
    if (argc < 2) {
        std::printf("usage: %ls \"<Control install dir>\"\n", argv[0]);
        return 2;
    }
    wchar_t self_path[MAX_PATH] = {};
    GetModuleFileNameW(nullptr, self_path, MAX_PATH);
    std::wstring here = self_path;
    const std::wstring exe = here.substr(here.find_last_of(L'\\') + 1);
    here.resize(here.find_last_of(L'\\') + 1);
    const bool dx11 = _wcsicmp(exe.c_str(), L"Control_DX11.exe") == 0;
    const wchar_t *suffix = dx11 ? L"_rmdwin7_f.dll" : L"_rmdwin10_f.dll";

    // Seed a dummy previous log so we verify .prev.log rotation on startup
    const std::wstring cur_log = here + L"ControlTexturePoolGuard.log";
    const std::wstring prev_log = here + L"ControlTexturePoolGuard.prev.log";
    DeleteFileW(prev_log.c_str());
    if (!dx11) {
        HANDLE hs = CreateFileW(cur_log.c_str(), GENERIC_WRITE, FILE_SHARE_READ, nullptr,
                                CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (hs != INVALID_HANDLE_VALUE) {
            const char *marker = "PREV_SESSION_MARKER\r\n";
            DWORD wr = 0;
            WriteFile(hs, marker, 21, &wr, nullptr);
            CloseHandle(hs);
        }
    }

    // Preload our proxy iphlpapi.dll from the test dir BEFORE loading rl/renderer
    HMODULE proxy = LoadLibraryW((here + L"iphlpapi.dll").c_str());
    if (!proxy) {
        std::printf("FAIL: could not load local iphlpapi.dll (%lu)\n", GetLastError());
        return 1;
    }
    // Verify real Windows forwarding works (IcmpCreateFile -> real System32 iphlpapi.dll)
    using icmp_create_fn = HANDLE(WINAPI *)();
    using icmp_close_fn = BOOL(WINAPI *)(HANDLE);
    auto icmp_create = reinterpret_cast<icmp_create_fn>(GetProcAddress(proxy, "IcmpCreateFile"));
    auto icmp_close = reinterpret_cast<icmp_close_fn>(GetProcAddress(proxy, "IcmpCloseHandle"));
    if (!icmp_create || !icmp_close) {
        std::printf("FAIL: missing forwarded IcmpCreateFile/IcmpCloseHandle\n");
        return 1;
    }
    HANDLE hicmp = icmp_create();
    std::printf("OK  forwarded IcmpCreateFile -> %p\n", hicmp);
    if (hicmp != INVALID_HANDLE_VALUE && hicmp != nullptr)
        icmp_close(hicmp);

    std::wstring game = argv[1];
    if (!game.empty() && game.back() != L'\\')
        game += L'\\';
    HMODULE renderer = nullptr;
    for (const wchar_t *part : {L"rl", L"renderer"}) {
        std::wstring dll = game + part + suffix;
        HMODULE mod = LoadLibraryExW(dll.c_str(), nullptr, LOAD_WITH_ALTERED_SEARCH_PATH);
        if (!mod) {
            std::printf("FAIL: could not load %ls (%lu)\n", dll.c_str(), GetLastError());
            TerminateProcess(GetCurrentProcess(), 1);
        }
        renderer = mod;
    }

    using get_pool_fn = unsigned __int64(__cdecl *)();
    auto get_pool = reinterpret_cast<get_pool_fn>(
        GetProcAddress(renderer, "?getPoolSizeMB@TextureResource@rend@@SA_KXZ"));
    if (!get_pool) {
        std::printf("FAIL: getPoolSizeMB export missing\n");
        TerminateProcess(GetCurrentProcess(), 1);
    }

    const unsigned long long before = get_pool();
    std::printf("INFO pool immediately on load = %llu MB\n", before);
    std::fflush(stdout);
    unsigned long long after = before;
    for (int i = 0; i < 20; ++i) {
        Sleep(250);
        after = get_pool();
        if (!dx11 && after > before)
            break;
    }
    std::printf("INFO pool after PoolGuard tick = %llu MB\n", after);
    std::fflush(stdout);

    // Read log
    HANDLE hlog = CreateFileW((here + L"ControlTexturePoolGuard.log").c_str(),
                              GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr, OPEN_EXISTING, 0, nullptr);
    if (hlog != INVALID_HANDLE_VALUE) {
        DWORD sz = GetFileSize(hlog, nullptr);
        std::string txt(sz, '\0');
        DWORD got = 0;
        ReadFile(hlog, txt.data(), sz, &got, nullptr);
        CloseHandle(hlog);
        std::printf("---- ControlTexturePoolGuard.log ----\n%s---- end ----\n", txt.c_str());
    } else {
        std::printf("FAIL: ControlTexturePoolGuard.log missing\n");
        std::fflush(stdout);
        TerminateProcess(GetCurrentProcess(), 1);
    }

    // Verify simulated fast-travel shrink attack: drop pool down to 80 MB & confirm PoolGuard snaps it back!
    int fail = 0;
    if (!dx11) {
        if (GetFileAttributesW(prev_log.c_str()) == INVALID_FILE_ATTRIBUTES) {
            std::printf("FAIL: ControlTexturePoolGuard.prev.log was not created\n");
            fail = 1;
        } else {
            HANDLE hp = CreateFileW(prev_log.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr,
                                    OPEN_EXISTING, 0, nullptr);
            char pbuf[64] = {};
            DWORD pgot = 0;
            if (hp != INVALID_HANDLE_VALUE) {
                ReadFile(hp, pbuf, 63, &pgot, nullptr);
                CloseHandle(hp);
            }
            if (std::string(pbuf).find("PREV_SESSION_MARKER") == std::string::npos) {
                std::printf("FAIL: .prev.log missing prior session marker\n");
                fail = 1;
            } else {
                std::printf("OK  .prev.log rotation PASSED\n");
            }
        }
        if (after != 1536 && after != 2048 && after != 3072 && after != 1024) {
            std::printf("FAIL: unexpected DX12 pool %llu MB\n", after);
            fail = 1;
        } else if (after <= before) {
            std::printf("FAIL: expected DX12 pool lifted above %llu MB, got %llu MB\n", before, after);
            fail = 1;
        } else {
            HMODULE rl = GetModuleHandleW(L"rl_rmdwin10_f.dll");
            using get_tw_fn = void *(__cdecl *)(const char *);
            auto get_tw = reinterpret_cast<get_tw_fn>(
                GetProcAddress(rl, "?getTweakable@BaseTweakable@d@@SAPEAV12@PEBD@Z"));
            auto *pool_tw = reinterpret_cast<uint8_t *>(get_tw("Texture Streaming:Target texture pool size MB"));
            if (pool_tw) {
                *reinterpret_cast<int32_t *>(pool_tw + 0xB0) = 80;
                *(pool_tw + 0xAC) = 1;
                std::printf("INFO simulated DX12 fast-travel shrink to 80 MB (now=%llu MB)\n", get_pool());
                std::fflush(stdout);
                unsigned long long recovered = get_pool();
                for (int i = 0; i < 12 && recovered != after; ++i) {
                    Sleep(150);
                    recovered = get_pool();
                }
                std::printf("INFO pool after PoolGuard recovery = %llu MB\n", recovered);
                if (recovered != after) {
                    std::printf("FAIL: expected recovery to %llu MB, got %llu MB\n", after, recovered);
                    fail = 1;
                } else {
                    std::printf("OK  fast-travel shrink recovery PASSED (%llu MB)\n", recovered);
                }
            }
        }
    } else {
        if (after != before) {
            std::printf("FAIL: DX11 should stay untouched (%llu != %llu)\n", before, after);
            fail = 1;
        } else {
            std::printf("OK  DX11 left untouched (before=%llu, after=%llu)\n", before, after);
        }
    }

    std::fflush(stdout);
    TerminateProcess(GetCurrentProcess(), fail);
    return fail;
}
