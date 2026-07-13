@echo off
setlocal
cd /d "%~dp0"

where msbuild >nul 2>&1
if errorlevel 1 (
  echo [!] Khong tim thay msbuild trong PATH.
  echo     Mo "Developer Command Prompt for VS" roi chay lai, hoac build bang Visual Studio.
  exit /b 1
)

echo Building MistToggle (Release^|Win32)...
msbuild MistToggle.sln /p:Configuration=Release /p:Platform=Win32 /m
if errorlevel 1 exit /b 1

echo.
echo OK: bin\Release\MistToggle.dll
echo Copy file nay vao thu muc Plugins cua Mach3 (thuong la C:\Mach3\Plugins\).
endlocal
