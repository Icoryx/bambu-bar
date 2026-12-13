@echo off
rem Builds the Bambu Bar Build installer from source: double-click this file, or run it from a terminal.
rem Everything it does is in windows\build.ps1 (options: -Arch x64^|arm64, -FFmpeg ^<folder^>, -SkipPrerequisites).
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0windows\build.ps1" %*
set result=%errorlevel%
echo.
if not "%result%"=="0" echo The build failed: see the messages above.
rem Keep the window open when double-clicked.
echo %cmdcmdline% | find /i "%~0" >nul && pause
exit /b %result%
