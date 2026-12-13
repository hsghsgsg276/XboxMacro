@echo off
rem 打开一个已带 git 的终端（便携版 git 在 tools\git）
setlocal
set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"
set "PATH=%ROOT%\tools\git\bin;%ROOT%\tools\git\usr\bin;%PATH%"
cd /d "%ROOT%"
echo.
echo   便携 Git 终端 - 工作目录: %ROOT%
echo   git status / git add . / git commit -m "..." / git remote add origin ^<url^> / git push -u origin main
echo.
cmd /k
