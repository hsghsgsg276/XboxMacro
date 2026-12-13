@echo off
rem 启动设置界面（唯一入口）
start "" powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0scripts\gui.ps1" -Root "%~dp0."
