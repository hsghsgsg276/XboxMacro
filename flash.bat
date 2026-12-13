@echo off
rem ============================================================
rem  Xbox 宏盒子 —— 烧录（自动等待 BOOTSEL 盘）
rem
rem  用法：
rem    flash.bat            烧正式固件 firmware\build\xbox_macro.uf2
rem    flash.bat diag       烧诊断固件 firmware_diag\build\xbox_diag.uf2
rem    flash.bat 路径.uf2    烧指定文件
rem
rem  操作：按住板子 BOOT 键 → 插 USB → 松开，脚本会自己找到盘并拷贝
rem ============================================================
setlocal
set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"

set "FW=%~1"
if "%FW%"==""        set "FW=%ROOT%\firmware\build\xbox_macro.uf2"
if /i "%FW%"=="diag" set "FW=%ROOT%\firmware_diag\build\xbox_diag.uf2"

if not exist "%FW%" (
    echo [X] 找不到固件：%FW%
    echo     先编译：build.bat
    pause
    exit /b 1
)

echo 固件：%FW%
echo.
echo 请按住板子上的 BOOT 键，再把 USB 线插到电脑，然后松开。
echo 正在等待 BOOTSEL 盘（最多 60 秒）...
echo.

set /a N=0
:wait
set "DEST="
for %%d in (D E F G H I J K L M N O P Q R S T U V W X Y Z) do (
    if exist "%%d:\INFO_UF2.TXT" set "DEST=%%d:"
)
if not "%DEST%"=="" goto found
set /a N+=1
if %N% GEQ 60 goto timeout
ping -n 2 127.0.0.1 >nul
goto wait

:found
echo 检测到 BOOTSEL 盘：%DEST%
copy /y "%FW%" "%DEST%\" >nul
if errorlevel 1 (
    echo [X] 拷贝失败，请重试
    pause
    exit /b 1
)
echo.
echo [OK] 已写入 %DEST%\，板子会自动重启，固件生效。
timeout /t 3 >nul
exit /b 0

:timeout
echo [X] 60 秒内没有检测到 BOOTSEL 盘。
echo     确认：按住 BOOT 再插 USB，插的是板子的 Type-C 口，数据线可用。
pause
exit /b 1
