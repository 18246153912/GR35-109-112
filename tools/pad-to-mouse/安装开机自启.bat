@echo off
chcp 65001 >nul
setlocal
set DIR=%~dp0
set PS=%DIR%PadToMouse.ps1
set LNK=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\手柄转鼠标.lnk

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$w=New-Object -ComObject WScript.Shell;" ^
  "$s=$w.CreateShortcut('%LNK%');" ^
  "$s.TargetPath='powershell.exe';" ^
  "$s.Arguments='-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"%PS%\"';" ^
  "$s.WorkingDirectory='%DIR%';" ^
  "$s.WindowStyle=7;" ^
  "$s.Description='串流时把掌机手柄当鼠标';" ^
  "$s.Save();"

if exist "%LNK%" (
  echo 已设置开机自启：%LNK%
) else (
  echo 设置失败，请右键以管理员身份运行本文件
)
pause
