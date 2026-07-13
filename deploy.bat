@echo off
setlocal EnableExtensions EnableDelayedExpansion

rem =============================================================================
rem deploy.bat — Build (tuy chon) va copy MistPulse vao C:\Mach3
rem
rem Cach dung:
rem   deploy.bat              Build + deploy vao C:\Mach3 (profile Mach3Mill)
rem   deploy.bat -nobuild     Chi copy, khong build
rem   deploy.bat -profile Mach3Mill
rem   deploy.bat -mach C:\Mach3
rem =============================================================================

cd /d "%~dp0"

set "MACH_ROOT=C:\Mach3"
set "PROFILE=Mach3Mill"
set "DO_BUILD=1"

:parse
if "%~1"=="" goto parsed
if /i "%~1"=="-nobuild" (
  set "DO_BUILD=0"
  shift
  goto parse
)
if /i "%~1"=="-mach" (
  set "MACH_ROOT=%~2"
  shift
  shift
  goto parse
)
if /i "%~1"=="-profile" (
  set "PROFILE=%~2"
  shift
  shift
  goto parse
)
echo [!] Tham so khong hop le: %~1
echo     deploy.bat [-nobuild] [-mach C:\Mach3] [-profile Mach3Mill]
exit /b 1

:parsed

set "PLUGINS=%MACH_ROOT%\Plugins"
set "MACROS=%MACH_ROOT%\macros\%PROFILE%"
set "DLL_SRC=%~dp0bin\Release\MistToggle.dll"
set "INI_SRC=%~dp0MistPulse.ini"

echo.
echo === MistPulse deploy ===
echo Mach3 : %MACH_ROOT%
echo Profile macros: %MACROS%
echo.

if not exist "%MACH_ROOT%\" (
  echo [!] Khong thay thu muc %MACH_ROOT%
  exit /b 1
)

if "%DO_BUILD%"=="1" (
  call :find_msbuild
  if errorlevel 1 exit /b 1
  echo [1/3] Build Release^|Win32...
  "!MSBUILD!" "%~dp0MistToggle.sln" /p:Configuration=Release /p:Platform=Win32 /m /v:minimal
  if errorlevel 1 (
    echo [!] Build that bai.
    exit /b 1
  )
) else (
  echo [1/3] Bo qua build ^(-nobuild^)
)

if not exist "%DLL_SRC%" (
  echo [!] Khong thay %DLL_SRC%
  echo     Chay khong co -nobuild de build truoc.
  exit /b 1
)

if not exist "%PLUGINS%\" mkdir "%PLUGINS%"
if not exist "%MACROS%\" (
  echo [!] Khong thay %MACROS%
  echo     Kiem tra -profile ^(ten profile XML, vd Mach3Mill^)
  exit /b 1
)

echo [2/3] Copy DLL...
copy /Y "%DLL_SRC%" "%PLUGINS%\MistToggle.dll" >nul
if errorlevel 1 (
  echo [!] Khong copy duoc MistToggle.dll — co the Mach3 dang mo. Dong Mach3 roi chay lai.
  exit /b 1
)

echo [3/3] Copy macros + ini...
copy /Y "%~dp0macros\M200.m1s"  "%MACROS%\M200.m1s"  >nul
copy /Y "%~dp0macros\M201.m1s"  "%MACROS%\M201.m1s"  >nul
copy /Y "%~dp0macros\M1007.m1s" "%MACROS%\M1007.m1s" >nul
copy /Y "%~dp0macros\M1009.m1s" "%MACROS%\M1009.m1s" >nul
copy /Y "%~dp0macros\TestMistPulse-Start.tap" "%MACROS%\TestMistPulse-Start.tap" >nul

if exist "%INI_SRC%" (
  if not exist "%MACH_ROOT%\MistPulse.ini" (
    copy /Y "%INI_SRC%" "%MACH_ROOT%\MistPulse.ini" >nul
    echo     Tao moi MistPulse.ini
  ) else (
    echo     Giu MistPulse.ini hien co ^(khong ghi de^)
  )
)

echo.
echo === Xong ===
echo   %PLUGINS%\MistToggle.dll
echo   %MACROS%\M200.m1s / M201.m1s / M1007.m1s / M1009.m1s
echo   %MACH_ROOT%\MistPulse.ini
echo.
echo Mo Mach3 -^> Config Plugins -^> bat MistPulse
echo Bat timer: M200 + Cycle Start  ^|  Tat: M201
echo Config timer ^(ms^): Config Plugins -^> CONFIG
echo.
endlocal
exit /b 0

:find_msbuild
set "MSBUILD="
where msbuild >nul 2>&1
if not errorlevel 1 (
  for /f "delims=" %%i in ('where msbuild') do (
    set "MSBUILD=%%i"
    exit /b 0
  )
)

set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if exist "%VSWHERE%" (
  for /f "usebackq delims=" %%i in (`"%VSWHERE%" -latest -products * -requires Microsoft.Component.MSBuild -find "MSBuild\**\Bin\MSBuild.exe"`) do (
    set "MSBUILD=%%i"
    exit /b 0
  )
)

echo [!] Khong tim thay MSBuild. Cai VS Build Tools hoac dung: deploy.bat -nobuild
exit /b 1
