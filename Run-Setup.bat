@echo off
title Qwen3.5 35B local setup
echo This runs scripts\setup.ps1 in PowerShell. The execution-policy bypass applies to this one run only.
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\setup.ps1"
echo.
pause
