@echo off
rem ============================================================
rem  Xbox 宏盒子 —— 一键编译（纯 PowerShell 生成，不需要 Python）
rem  产物：firmware\build\xbox_macro.uf2
rem  中文/空格路径会自动通过纯英文目录联接 + GCC 桥接处理
rem ============================================================
setlocal
set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"

rem 路径检查
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\scripts\check_path.ps1" -Root "%ROOT%"
if errorlevel 1 exit /b 1
if not exist "%ROOT%\tools\gcc\bin\arm-none-eabi-gcc.exe" (
    echo [X] 缺少绿色工具链
    echo     先运行：powershell -ExecutionPolicy Bypass -File "%ROOT%\scripts\setup-toolchain.ps1"
    exit /b 1
)

rem 中文/空格路径：建立纯英文项目访问路径与 GCC 桥接；纯英文路径则直接返回原路径
set "PROJ_ROOT="
set "GCC_ROOT="
for /f "usebackq tokens=1,* delims==" %%A in (`powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\scripts\prepare-ascii-env.ps1" -Root "%ROOT%"`) do call :env "%%A" "%%B"
if not defined PROJ_ROOT (
    echo [X] 纯英文路径准备失败，请看上面的错误信息
    exit /b 1
)
if not defined GCC_ROOT set "GCC_ROOT=%ROOT%\tools\gcc"

set "PATH=%PROJ_ROOT%\tools\cmake\bin;%PROJ_ROOT%\tools\ninja;%GCC_ROOT%\bin;%PATH%"
set "PICO_SDK_PATH=%PROJ_ROOT%\tools\pico-sdk"

echo [1/4] 生成配置头 firmware\src\macro_config.h ...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\scripts\gen_config.ps1"
if errorlevel 1 exit /b 1

rem 缓存里记录的是绝对路径，换电脑/换目录后必须先清掉，否则链接会报找不到 crt0.o
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\scripts\check_cache.ps1" -Root "%PROJ_ROOT%"
if errorlevel 1 (
    echo [X] 构建缓存清理失败，请关闭占用 firmware\build 的程序（界面窗口、编辑器、杀毒软件）后再试
    exit /b 1
)
if not exist "%PROJ_ROOT%\firmware\build\CMakeCache.txt" (
    echo [2/4] CMake 配置 ...
    cmake -S "%PROJ_ROOT%\firmware" -B "%PROJ_ROOT%\firmware\build" -G Ninja ^
        -DPICO_BOARD=pico2 -DPICO_PLATFORM=rp2350 ^
        -DPICO_SDK_PATH="%PROJ_ROOT%\tools\pico-sdk" ^
        -DPICO_TOOLCHAIN_PATH="%GCC_ROOT%" ^
        -DPICO_NO_PICOTOOL=1
    if errorlevel 1 exit /b 1
) else (
    echo [2/4] CMake 已配置，跳过
)

echo [3/4] 编译 ...
cmake --build "%PROJ_ROOT%\firmware\build"
if errorlevel 1 exit /b 1

echo [4/4] 打包 UF2 ...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\scripts\bin2uf2.ps1" -In "%PROJ_ROOT%\firmware\build\xbox_macro.bin" -Out "%PROJ_ROOT%\firmware\build\xbox_macro.uf2"
if errorlevel 1 exit /b 1

echo.
echo [OK] %ROOT%\firmware\build\xbox_macro.uf2
exit /b 0

:env
if /i "%~1"=="PROJ_ROOT" set "PROJ_ROOT=%~2"
if /i "%~1"=="GCC_ROOT" set "GCC_ROOT=%~2"
exit /b 0
