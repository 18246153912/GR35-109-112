@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo 正在启动 手柄转鼠标…
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0PadToMouse.ps1"
pause
