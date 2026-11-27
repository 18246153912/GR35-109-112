@echo off
chcp 65001 >nul
echo 正在停止「手柄转鼠标」…
powershell -NoProfile -Command "Get-CimInstance Win32_Process -Filter \"Name='powershell.exe'\" | Where-Object { $_.CommandLine -like '*PadToMouse.ps1*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }"
echo 已停止。
pause
