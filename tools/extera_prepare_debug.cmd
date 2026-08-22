@echo off
setlocal

call "D:\VS2026BuildTools\Common7\Tools\VsDevCmd.bat" -arch=amd64 -host_arch=amd64 -vcvars_ver=14.44
if errorlevel 1 exit /b 1

set "Platform=x64"
set "PATH=C:\Users\33176\AppData\Local\Programs\Python\Python310;%PATH%"
call "%~dp0..\Telegram\build\prepare\win.bat" skip-release
exit /b %errorlevel%
