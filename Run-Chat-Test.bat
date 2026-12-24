@echo off
title Qwen3.5 35B chat test
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\test-chat.ps1" -Prompt "Explain in two sentences why a 35B Mixture-of-Experts model can run on an 8 GB GPU."
echo.
pause
