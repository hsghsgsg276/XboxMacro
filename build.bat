@echo off
rem ============================================================
rem  Xbox 宏盒子 —— 一键编译
rem  产物：firmware\build\xbox_macro.uf2
rem ============================================================
setlocal
set PYTHONIOENCODING=gbk
set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"
set "PATH=%ROOT%\tools\cmake\bin;%ROOT%\tools\ninja;%ROOT%\tools\gcc\bin;%PATH%"
set "PICO_SDK_PATH=%ROOT%\tools\pico-sdk"

if not exist "%ROOT%\tools\gcc\bin\arm-none-eabi-gcc.exe" (
    echo [X] 缺少绿色工具链
    echo     请先运行：powershell -ExecutionPolicy Bypass -File "%ROOT%\scripts\setup-toolchain.ps1"
    exit /b 1
)

set "PY="
where python >nul 2>&1 && set "PY=python"
if not defined PY ( where py >nul 2>&1 && set "PY=py -3" )
if not defined PY (
    echo [X] 找不到 Python 3，请安装后重试
    exit /b 1
)

echo [1/4] 生成配置头 firmware\src\macro_config.h ...
%PY% "%ROOT%\scripts\gen_config.py"
if errorlevel 1 exit /b 1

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
%PY% "%ROOT%\scripts\bin2uf2.py" "%ROOT%\firmware\build\xbox_macro.bin" "%ROOT%\firmware\build\xbox_macro.uf2"
if errorlevel 1 exit /b 1

echo.
echo [OK] %ROOT%\firmware\build\xbox_macro.uf2
exit /b 0
