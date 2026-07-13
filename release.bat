@echo off
setlocal EnableExtensions EnableDelayedExpansion

rem =============================================================================
rem release.bat — Build, dong goi zip, tao GitHub Release bang gh
rem
rem Cach dung:
rem   release.bat                 Tag = v0.1.0 (mac dinh)
rem   release.bat v1.2.3          Tag / version chi dinh
rem   release.bat v1.2.3 -nobuild Bo qua build
rem   release.bat v1.2.3 -draft   Tao draft release
rem =============================================================================

cd /d "%~dp0"

set "VERSION=v0.1.0"
set "DO_BUILD=1"
set "DRAFT="
set "GIT=C:\Program Files\Git\cmd\git.exe"
set "GH=C:\Program Files\GitHub CLI\gh.exe"
set "MSBUILD="

if not "%~1"=="" (
  echo %~1 | findstr /r /c:"^-.*" >nul
  if errorlevel 1 (
    set "VERSION=%~1"
    shift
  )
)

:parse
if "%~1"=="" goto parsed
if /i "%~1"=="-nobuild" ( set "DO_BUILD=0" & shift & goto parse )
if /i "%~1"=="-draft" ( set "DRAFT=--draft" & shift & goto parse )
echo [!] Tham so khong hop le: %~1
exit /b 1
:parsed

echo %VERSION% | findstr /r /c:"^v[0-9]" >nul
if errorlevel 1 (
  echo [!] Version phai dang vX.Y.Z ^(vd v0.1.0^), nhan duoc: %VERSION%
  exit /b 1
)

if not exist "%GIT%" (
  echo [!] Khong thay git: %GIT%
  exit /b 1
)
if not exist "%GH%" (
  echo [!] Khong thay gh. Cai: winget install GitHub.cli
  exit /b 1
)

echo.
echo === MistPulse release %VERSION% ===
echo.

rem --- Build ---
if "%DO_BUILD%"=="1" (
  call :find_msbuild
  if errorlevel 1 exit /b 1
  echo [1/4] Build Release^|Win32...
  "!MSBUILD!" "%~dp0MistToggle.sln" /p:Configuration=Release /p:Platform=Win32 /m /v:minimal
  if errorlevel 1 ( echo [!] Build that bai. & exit /b 1 )
) else (
  echo [1/4] Bo qua build
)

if not exist "%~dp0bin\Release\MistToggle.dll" (
  echo [!] Thieu bin\Release\MistToggle.dll
  exit /b 1
)

rem --- Package ---
echo [2/4] Dong goi zip...
set "DIST=%~dp0dist"
set "STAGE=%DIST%\MistPulse-%VERSION%"
set "ZIP=%DIST%\MistPulse-%VERSION%.zip"

if exist "%STAGE%" rmdir /s /q "%STAGE%"
if exist "%ZIP%" del /f /q "%ZIP%"
mkdir "%STAGE%\Plugins" 2>nul
mkdir "%STAGE%\macros" 2>nul

copy /Y "%~dp0bin\Release\MistToggle.dll" "%STAGE%\Plugins\MistToggle.dll" >nul
copy /Y "%~dp0MistPulse.ini" "%STAGE%\MistPulse.ini" >nul
copy /Y "%~dp0README.md" "%STAGE%\README.md" >nul
copy /Y "%~dp0deploy.bat" "%STAGE%\deploy.bat" >nul
copy /Y "%~dp0macros\M200.m1s" "%STAGE%\macros\M200.m1s" >nul
copy /Y "%~dp0macros\M201.m1s" "%STAGE%\macros\M201.m1s" >nul
copy /Y "%~dp0macros\M1007.m1s" "%STAGE%\macros\M1007.m1s" >nul
copy /Y "%~dp0macros\M1009.m1s" "%STAGE%\macros\M1009.m1s" >nul
copy /Y "%~dp0macros\TestMistPulse-Start.tap" "%STAGE%\macros\TestMistPulse-Start.tap" >nul

(
  echo MistPulse %VERSION%
  echo.
  echo Cai dat nhanh:
  echo   1. Dong Mach3
  echo   2. Copy Plugins\MistToggle.dll -^> C:\Mach3\Plugins\
  echo   3. Copy macros\* -^> C:\Mach3\macros\^<profile^>\  ^(vd Mach3Mill^)
  echo   4. Copy MistPulse.ini -^> C:\Mach3\  ^(neu chua co^)
  echo   5. Mo Mach3 -^> Config Plugins -^> bat MistPulse
  echo   6. Bat: M200 + Cycle Start   Tat: M201
  echo   7. Config timer ^(ms^): Config Plugins -^> CONFIG
) > "%STAGE%\INSTALL.txt"

powershell -NoProfile -Command "Compress-Archive -Path '%STAGE%\*' -DestinationPath '%ZIP%' -Force"
if not exist "%ZIP%" (
  echo [!] Tao zip that bai.
  exit /b 1
)
echo     -^> %ZIP%

rem --- Auth check ---
"%GH%" auth status >nul 2>&1
if errorlevel 1 (
  echo [!] Chua dang nhap gh. Chay: gh auth login
  echo     Roi chay lai: release.bat %VERSION% -nobuild
  exit /b 1
)

rem --- Tag + push ---
echo [3/4] Tag %VERSION%...
set "GIT_SSH_COMMAND=ssh -i d:/setup/dev-key/pri -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new"
"%GIT%" -C "%~dp0." rev-parse "%VERSION%" >nul 2>&1
if not errorlevel 1 (
  echo     Tag da ton tai local, dung lai.
) else (
  "%GIT%" -C "%~dp0." tag -a "%VERSION%" -m "Release %VERSION%"
)
"%GIT%" -C "%~dp0." push origin "%VERSION%"
if errorlevel 1 (
  echo [!] Push tag that bai.
  exit /b 1
)

rem --- GitHub Release ---
echo [4/4] Tao GitHub Release...
set "NOTES=%DIST%\release-notes-%VERSION%.md"
(
  echo ## MistPulse %VERSION%
  echo.
  echo Plugin Mach3 pulse Mist: ON/OFF theo `OnMs`/`OffMs` trong `MistPulse.ini`.
  echo.
  echo ### Cai dat
  echo 1. Dong Mach3
  echo 2. Copy `Plugins\MistToggle.dll` vao `C:\Mach3\Plugins\`
  echo 3. Copy `macros\*` vao `C:\Mach3\macros\^<profile^>\`
  echo 4. Copy `MistPulse.ini` vao `C:\Mach3\` neu chua co
  echo 5. Bat plugin **MistPulse**, dung **M200** / **M201** +(Cycle Start^)
  echo.
  echo ### File trong zip
  echo - `Plugins/MistToggle.dll`
  echo - `macros/M200.m1s`, `M201.m1s`, `M1007.m1s`, `M1009.m1s`
  echo - `MistPulse.ini`, `INSTALL.txt`, `README.md`
) > "%NOTES%"

"%GH%" release view "%VERSION%" >nul 2>&1
if not errorlevel 1 (
  echo     Release da ton tai, upload lai asset...
  "%GH%" release upload "%VERSION%" "%ZIP%" --clobber
) else (
  "%GH%" release create "%VERSION%" "%ZIP%" --title "MistPulse %VERSION%" --notes-file "%NOTES%" %DRAFT%
)
if errorlevel 1 (
  echo [!] Tao/upload release that bai.
  exit /b 1
)

echo.
echo === Xong ===
"%GH%" release view "%VERSION%" --web 2>nul
"%GH%" release view "%VERSION%"
echo.
endlocal
exit /b 0

:find_msbuild
set "MSBUILD="
where msbuild >nul 2>&1
if not errorlevel 1 (
  for /f "delims=" %%i in ('where msbuild') do ( set "MSBUILD=%%i" & exit /b 0 )
)
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if exist "%VSWHERE%" (
  for /f "usebackq delims=" %%i in (`"%VSWHERE%" -latest -products * -requires Microsoft.Component.MSBuild -find "MSBuild\**\Bin\MSBuild.exe"`) do (
    set "MSBUILD=%%i"
    exit /b 0
  )
)
echo [!] Khong tim thay MSBuild
exit /b 1
