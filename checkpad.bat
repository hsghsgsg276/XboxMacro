@echo off
rem 手柄按键实时检测（看到的就是游戏看到的东西）
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\checkpad.ps1"
pause
