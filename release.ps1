# release.ps1 — Build, dong goi zip, tao GitHub Release
# Usage:
#   .\release.ps1
#   .\release.ps1 -Version v0.1.0
#   .\release.ps1 -Version v1.2.3 -NoBuild
#   .\release.ps1 -Version v0.1.0 -Draft

param(
    [string]$Version = "v0.1.0",
    [switch]$NoBuild,
    [switch]$Draft
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

function Invoke-Git {
    param([Parameter(ValueFromRemainingArguments = $true)][string[]]$GitArgs)
    $old = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $output = & $git @GitArgs 2>&1
    $code = $LASTEXITCODE
    $ErrorActionPreference = $old
    foreach ($line in $output) { Write-Host $line }
    return $code
}

if ($Version -notmatch '^v\d+\.\d+\.\d+') {
    throw "Version phai dang vX.Y.Z (vd v0.1.0), nhan: $Version"
}

$git = "C:\Program Files\Git\cmd\git.exe"
$gh = "C:\Program Files\GitHub CLI\gh.exe"
if (-not (Test-Path $git)) { throw "Khong thay git: $git" }
if (-not (Test-Path $gh)) { throw "Khong thay gh. Cai: winget install GitHub.cli" }

# gh can can git trong PATH
$env:Path = "C:\Program Files\Git\cmd;C:\Program Files\Git\bin;C:\Program Files\GitHub CLI;" + $env:Path
$env:GIT_SSH_COMMAND = 'ssh -i "d:/setup/dev-key/pri" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new'

Write-Host ""
Write-Host "=== MistPulse release $Version ==="
Write-Host ""

# --- Build ---
if (-not $NoBuild) {
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $msbuild = & $vswhere -latest -products * -requires Microsoft.Component.MSBuild -find "MSBuild\**\Bin\MSBuild.exe" |
        Select-Object -First 1
    if (-not $msbuild) { throw "Khong tim thay MSBuild" }
    Write-Host "[1/4] Build Release|Win32..."
    & $msbuild "$PSScriptRoot\MistToggle.sln" /p:Configuration=Release /p:Platform=Win32 /m /v:minimal
    if ($LASTEXITCODE -ne 0) { throw "Build that bai" }
} else {
    Write-Host "[1/4] Bo qua build"
}

$dll = Join-Path $PSScriptRoot "bin\Release\MistToggle.dll"
if (-not (Test-Path $dll)) { throw "Thieu $dll" }

# --- Package ---
Write-Host "[2/4] Dong goi zip..."
$dist = Join-Path $PSScriptRoot "dist"
$stage = Join-Path $dist "MistPulse-$Version"
$zip = Join-Path $dist "MistPulse-$Version.zip"

if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
if (Test-Path $zip) { Remove-Item $zip -Force }
New-Item -ItemType Directory -Force (Join-Path $stage "Plugins") | Out-Null
New-Item -ItemType Directory -Force (Join-Path $stage "macros") | Out-Null

Copy-Item $dll (Join-Path $stage "Plugins\MistToggle.dll")
Copy-Item (Join-Path $PSScriptRoot "MistPulse.ini") (Join-Path $stage "MistPulse.ini")
Copy-Item (Join-Path $PSScriptRoot "README.md") (Join-Path $stage "README.md")
Copy-Item (Join-Path $PSScriptRoot "deploy.bat") (Join-Path $stage "deploy.bat")
foreach ($m in @("M200.m1s","M201.m1s","M1007.m1s","M1009.m1s","TestMistPulse-Start.tap")) {
    Copy-Item (Join-Path $PSScriptRoot "macros\$m") (Join-Path $stage "macros\$m")
}

@"
MistPulse $Version

Cai dat nhanh:
  1. Dong Mach3
  2. Copy Plugins\MistToggle.dll -> C:\Mach3\Plugins\
  3. Copy macros\* -> C:\Mach3\macros\<profile>\  (vd Mach3Mill)
  4. Copy MistPulse.ini -> C:\Mach3\  (neu chua co)
  5. Mo Mach3 -> Config Plugins -> bat MistPulse
  6. Bat: M200 + Cycle Start   Tat: M201
  7. Config timer (ms): Config Plugins -> CONFIG
"@ | Set-Content -Encoding ASCII (Join-Path $stage "INSTALL.txt")

Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $zip -Force
Write-Host "    -> $zip"

# --- Auth ---
& $gh auth status 2>$null
if ($LASTEXITCODE -ne 0) {
    throw "Chua dang nhap gh. Chay: gh auth login -h github.com -p ssh -w --skip-ssh-key"
}

# --- Tag ---
Write-Host "[3/4] Tag $Version..."
$exit = Invoke-Git "show-ref" "--tags" "--verify" "--quiet" "refs/tags/$Version"
if ($exit -ne 0) {
    $exit = Invoke-Git "tag" "-a" $Version "-m" "Release $Version"
    if ($exit -ne 0) { throw "Tao tag that bai" }
} else {
    Write-Host "    Tag da ton tai local"
}
$exit = Invoke-Git "push" "origin" $Version
if ($exit -ne 0) { throw "Push tag that bai" }

# --- Release ---
Write-Host "[4/4] Tao GitHub Release..."
$notes = Join-Path $dist "release-notes-$Version.md"
@"
## MistPulse $Version

Plugin Mach3 pulse Mist: ON/OFF theo ``OnMs``/``OffMs`` trong ``MistPulse.ini``.

### Cai dat
1. Dong Mach3
2. Copy ``Plugins/MistToggle.dll`` vao ``C:\Mach3\Plugins\``
3. Copy ``macros/*`` vao ``C:\Mach3\macros\<profile>\``
4. Copy ``MistPulse.ini`` vao ``C:\Mach3\`` neu chua co
5. Bat plugin **MistPulse**, dung **M200** / **M201** + Cycle Start

### File trong zip
- ``Plugins/MistToggle.dll``
- ``macros/M200.m1s``, ``M201.m1s``, ``M1007.m1s``, ``M1009.m1s``
- ``MistPulse.ini``, ``INSTALL.txt``, ``README.md``
"@ | Set-Content -Encoding UTF8 $notes

$ErrorActionPreference = "Continue"
& $gh release view $Version 2>$null | Out-Null
$viewExit = $LASTEXITCODE
$ErrorActionPreference = "Stop"

if ($viewExit -eq 0) {
    Write-Host "    Release da ton tai, upload lai asset..."
    & $gh release upload $Version $zip --clobber
} else {
    $ghArgs = @("release", "create", $Version, $zip, "--title", "MistPulse $Version", "--notes-file", $notes)
    if ($Draft) { $ghArgs += "--draft" }
    & $gh @ghArgs
}
if ($LASTEXITCODE -ne 0) { throw "Tao/upload release that bai" }

Write-Host ""
Write-Host "=== Xong ==="
& $gh release view $Version
Write-Host ""
& $gh release view $Version --json url -q .url
