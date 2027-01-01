@echo off
title WSA KernelSU installer
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-WSA.ps1" %*
echo.
pause
