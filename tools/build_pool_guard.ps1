param(
    [switch]$RunLiveTest,
    [string]$GameDir = "C:\Program Files (x86)\Steam\steamapps\common\Control"
)
$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path -Parent $PSScriptRoot
$SrcDir   = Join-Path $RepoRoot 'src'
$GenDir   = Join-Path $SrcDir 'generated'
$OutDir   = Join-Path $RepoRoot 'optional\texture_pool_guard'
$Clang    = 'C:\llvm-mingw\bin\x86_64-w64-mingw32-clang++.exe'
$Cc       = 'C:\llvm-mingw\bin\x86_64-w64-mingw32-clang.exe'

if (-not (Test-Path $Clang)) {
    throw "llvm-mingw compiler not found at $Clang"
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

Write-Host "[1/3] Generating iphlpapi.dll proxy stubs..." -ForegroundColor Cyan
& python (Join-Path $PSScriptRoot 'gen_iphlpapi_proxy.py') $GenDir
if ($LASTEXITCODE -ne 0) { throw "Proxy stub generation failed" }

Write-Host "[2/3] Compiling iphlpapi.dll (ControlTexturePoolGuard v1.3.0, hardened)..." -ForegroundColor Cyan
$objStub = Join-Path $env:TEMP 'iphlpapi_stubs.o'
$outDll  = Join-Path $OutDir 'iphlpapi.dll'
$defFile = Join-Path $GenDir 'iphlpapi.def'
$cppFile = Join-Path $SrcDir 'ControlTexturePoolGuard.cpp'

& $Cc -c (Join-Path $GenDir 'iphlpapi_stubs.s') -o $objStub
if ($LASTEXITCODE -ne 0) { throw "Assembly stub compile failed" }

$PrefixMap = "-ffile-prefix-map=$RepoRoot=."
& $Clang -shared -O2 -std=c++17 -Wall -Wextra -Werror -fvisibility=hidden $PrefixMap `
    -static-libgcc -static-libstdc++ -s '-Wl,--subsystem,windows' '-Wl,--build-id=none' `
    $cppFile $objStub $defFile -ladvapi32 -o $outDll
if ($LASTEXITCODE -ne 0) { throw "C++ DLL compile failed" }

Remove-Item $objStub -Force -ErrorAction SilentlyContinue
$sz = (Get-Item $outDll).Length
$hash = (Get-FileHash $outDll -Algorithm SHA256).Hash
Write-Host "[OK] Built $outDll ($sz bytes, SHA-256: $hash)" -ForegroundColor Green

# Also emit clean default INI next to the DLL
$iniPath = Join-Path $OutDir 'ControlTexturePoolGuard.ini'
if (-not (Test-Path $iniPath)) {
    @(
        "; ControlTexturePoolGuard settings (razzprime23, MIT License)"
        "; Root-cause tweakable discovery credited to Gabarsolon/texture-streaming-fixes (MIT License)."
        "[PoolGuard]"
        "Enabled=1"
        "; MinPoolMB: -1 = Auto from DXGI VRAM budget (recommended: 4GB->1024, 6GB->1536, 8GB->2048, 12GB+->3072)"
        ";             0 = Leave game's default 100 MB minimum untouched"
        ";          >256 = Custom pool floor in MB (e.g. 1536 or 2048)"
        "MinPoolMB=-1"
        "; BiasLimit: -1 = Leave game's default blur limit (10.0 mips)"
        ";            0.0..4.0 = Cap max mip blur (0.0 = force crispest text, may stutter if VRAM overflows)"
        "BiasLimit=-1"
        "; EnableInDX11: 0 = Off (DX11 never shrinks its texture pool), 1 = Also lift DX11 pool floor"
        "EnableInDX11=0"
        "; LoadWalkmanPlugin: 0 = Off (default), 1 = Load optional plugins\ControlWalkman.asi"
        "LoadWalkmanPlugin=0"
        "; Northlight clarity & streaming tweaks (-1 = leave game default)"
        "MaxDroppedMipsPlayer=0"
        "MaxDroppedMipsCharacters=0"
        "MaxTexReqMs=2.0"
        "; LogExtraTweakables: 1 = Log live runtime lighting/streaming tweakable values once"
        "LogExtraTweakables=1"
        "PollMs=250"
        "LogIntervalSec=10"
    ) | Set-Content -LiteralPath $iniPath -Encoding ASCII
}

if ($RunLiveTest) {
    Write-Host "[3/3] Running live DLL test against real Control binaries..." -ForegroundColor Cyan
    $testDir = Join-Path $env:TEMP 'ctpg_live_test'
    if (Test-Path $testDir) { Remove-Item $testDir -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $testDir | Out-Null
    Copy-Item $outDll (Join-Path $testDir 'iphlpapi.dll') -Force

    foreach ($exeName in @('Control_DX12.exe', 'Control_DX11.exe')) {
        $testExe = Join-Path $testDir $exeName
        & $Clang -O2 -std=c++17 -Wall -Wextra -Werror -municode -static-libgcc -static-libstdc++ `
            (Join-Path $SrcDir 'test_pool_guard_live.cpp') -o $testExe
        if ($LASTEXITCODE -ne 0) { throw "Test compile failed for $exeName" }
        Write-Host "`n--- LIVE TEST: $exeName ---" -ForegroundColor Yellow
        & $testExe $GameDir
        if ($LASTEXITCODE -ne 0) { throw "LIVE TEST FAILED for $exeName" }
    }
    Remove-Item $testDir -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "`n[ALL LIVE TESTS PASSED]" -ForegroundColor Green
}
