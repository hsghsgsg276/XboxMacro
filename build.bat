@echo off
rem ============================================================
rem  Xbox 宏盒子 —— 一键编译（纯 PowerShell 生成，不需要 Python）
rem  产物：firmware\build\xbox_macro.uf2
rem ============================================================
setlocal
set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"
set "PATH=%ROOT%\tools\cmake\bin;%ROOT%\tools\ninja;%ROOT%\tools\gcc\bin;%PATH%"
set "PICO_SDK_PATH=%ROOT%\tools\pico-sdk"

rem 路径必须是纯英文：cmake 遇中文会崩，或把乱码路径写进缓存，改回英文也一直报错
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\scripts\check_path.ps1" -Root "%ROOT%"
if errorlevel 1 exit /b 1
if not exist "%ROOT%\tools\gcc\bin\arm-none-eabi-gcc.exe" (
    echo [X] 缺少绿色工具链
    echo     先运行：powershell -ExecutionPolicy Bypass -File "%ROOT%\scripts\setup-toolchain.ps1"
    exit /b 1
)

echo [1/4] 生成配置头 firmware\src\macro_config.h ...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\scripts\gen_config.ps1"
if errorlevel 1 exit /b 1

rem 缓存里记录的是绝对路径，换电脑/换目录后必须先清掉，否则链接会报找不到 crt0.o
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\scripts\check_cache.ps1" -Root "%ROOT%"
if not exist "%ROOT%\firmware\build\CMakeCache.txt" (
    echo [2/4] CMake 配置 ...
    cmake -S "%ROOT%\firmware" -B "%ROOT%\firmware\build" -G Ninja ^
        -DPICO_BOARD=pico2 -DPICO_PLATFORM=rp2350 ^
        -DPICO_SDK_PATH="%ROOT%\tools\pico-sdk" ^
        -DPICO_TOOLCHAIN_PATH="%ROOT%\tools\gcc" ^
        -DPICO_NO_PICOTOOL=1
    if errorlevel 1 exit /b 1
) else (
    echo [2/4] CMake 已配置，跳过
)

echo [3/4] 编译 ...
cmake --build "%ROOT%\firmware\build"
if errorlevel 1 exit /b 1

echo [4/4] 打包 UF2 ...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\scripts\bin2uf2.ps1" -In "%ROOT%\firmware\build\xbox_macro.bin" -Out "%ROOT%\firmware\build\xbox_macro.uf2"
if errorlevel 1 exit /b 1

echo.
echo [OK] %ROOT%\firmware\build\xbox_macro.uf2
exit /b 0