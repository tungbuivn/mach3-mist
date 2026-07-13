@echo off
rem Wrapper goi release.ps1
rem   release.bat
rem   release.bat v0.1.0
rem   release.bat v0.1.0 -nobuild
rem   release.bat v0.1.0 -draft

setlocal
cd /d "%~dp0"

set "VERSION=v0.1.0"
set "EXTRA="

if not "%~1"=="" (
  echo %~1 | findstr /r /c:"^-.*" >nul
  if errorlevel 1 (
    set "VERSION=%~1"
    shift
  )
)

:loop
if "%~1"=="" goto run
if /i "%~1"=="-nobuild" set "EXTRA=%EXTRA% -NoBuild"
if /i "%~1"=="-draft" set "EXTRA=%EXTRA% -Draft"
shift
goto loop

:run
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0release.ps1" -Version "%VERSION%" %EXTRA%
exit /b %ERRORLEVEL%
