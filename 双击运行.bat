@echo off
if not exist "%~dp0power-check.ps1" (
  echo.
  echo   Please EXTRACT the zip first: right-click the zip ^> Extract All,
  echo   then double-click the .bat inside the extracted folder.
  echo.
  pause
  exit /b
)
powershell -NoProfile -WindowStyle Hidden -Command "Start-Process powershell -Verb RunAs -WindowStyle Hidden -ArgumentList '-NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File \"%~dp0launch.ps1\"'"
