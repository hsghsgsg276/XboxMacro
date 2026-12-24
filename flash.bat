@echo off
rem ============================================================
rem  Xbox 宏盒子 —— 烧录（自动等 BOOTSEL 盘，盘符不写死）
rem  用法：
rem    flash.bat            烧正式固件（优先 firmware\build，其次 prebuilt\xbox_macro.uf2）
rem    flash.bat 路径.uf2   烧指定文件
rem  操作：按住板子 BOOT 键 → 插 USB → 松开，脚本自己找盘并写入
rem ============================================================
setlocal
set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"

set "FW=%~1"
if not "%FW%"=="" goto have_fw
rem 优先用本地刚编译的固件；没有编译过则用仓库自带预编译固件（下载即用）
set "FW=%ROOT%\firmware\build\xbox_macro.uf2"
if exist "%FW%" goto have_fw
set "FW=%ROOT%\prebuilt\xbox_macro.uf2"
:have_fw

if not exist "%FW%" (
    echo [X] 找不到固件：%FW%
    echo     先编译 build.bat，或确认 prebuilt\ 目录里有预编译固件
    pause
    exit /b 1
)

echo 固件：%FW%
echo.
echo 请按住板子上的 BOOT 键，再把 USB 线插到电脑，然后松开手。
echo 正在等待 BOOTSEL 盘（最多 60 秒）...
echo.

set /a N=0
:wait
set "DEST="
for /f "usebackq delims=" %%d in (`powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\scripts\find-bootsel.ps1"`) do set "DEST=%%d"
if not "%DEST%"=="" goto found
set /a N+=1
if %N% GEQ 60 goto timeout
ping -n 2 127.0.0.1 >nul
goto wait

:found
echo 检测到 BOOTSEL 盘：%DEST%
set /a K=0
:copy
copy /y "%FW%" "%DEST%\" >nul
if not errorlevel 1 goto ok
set /a K+=1
if %K% GEQ 5 goto failed
ping -n 2 127.0.0.1 >nul
goto copy

:ok
echo.
echo [OK] 已写入 %DEST%\，板子会自动重启并运行新固件
timeout /t 3 >nul
exit /b 0

:failed
echo [X] 写入失败，拔掉 USB 重插一次再试
pause
exit /b 1

:timeout
echo [X] 60 秒内没有检测到 BOOTSEL 盘。
echo     确认：按住 BOOT 再插 USB，且插的是板子的 Type-C 口（不是手柄口）。
pause
exit /b 1
