# Builds the Bambu Bar Build installer from source, in one go (Windows PowerShell 5.1 or PowerShell 7):
#
#   1. installs what's missing, with winget: the .NET 10 SDK and Inno Setup 6
#   2. publishes the app (self-contained BambuBar.exe)
#   3. adds FFmpeg for the camera: -FFmpeg <folder> if given, else builds the minimal FFmpeg with windows\ffmpeg\build.sh
#      in WSL, else downloads it from this fork's latest release
#   4. writes THIRD-PARTY-NOTICES.txt (only when PowerShell 7 is installed; the installer works without it)
#   5. builds the installer with windows\installer\BambuBar.iss
#
# Rainmeter (the desktop widgets) isn't built in: the installer offers to download it.
#
# Easiest: double-click build-windows.cmd in the repository's root folder. Or, from any folder:
#   powershell -ExecutionPolicy Bypass -File windows\build.ps1 [-Arch x64|arm64] [-FFmpeg <folder>] [-SkipPrerequisites]
#
# The installer ends up in build\installer\, the files it's made from in build\local\<rid>\.
[CmdletBinding()]
param(
  [ValidateSet('x64', 'arm64')] [string] $Arch = $(if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'x64' }),
  # A folder with avcodec-63.dll, avutil-61.dll and swscale-10.dll (windows\ffmpeg\build.sh's <out>\<rid>).
  [string] $FFmpeg,
  # The WSL distribution that builds FFmpeg; default: the first that isn't Docker Desktop's.
  [string] $WslDistro,
  # Don't install anything; fail if the .NET 10 SDK or Inno Setup is missing (CI).
  [switch] $SkipPrerequisites,
  [string] $Out
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$repo = Split-Path $PSScriptRoot -Parent
$rid = "win-$Arch"
$fork = 'Icoryx/bambu-bar-build'
if (-not $Out) { $Out = Join-Path $repo 'build' }
$stage = Join-Path $Out "local\$rid"
$installerOut = Join-Path $Out 'installer'

function Write-Step([string] $text) { Write-Host ''; Write-Host "==> $text" -ForegroundColor Cyan }
function Update-Path {
  $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}
function Install-WithWinget([string] $id, [string] $what) {
  if ($SkipPrerequisites) { throw "$what is missing (and -SkipPrerequisites was given)." }
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    throw "$what is missing and winget isn't available to install it. Install $what yourself, then run this again."
  }
  Write-Host "Installing $what with winget..."
  & winget install --id $id --exact --accept-source-agreements --accept-package-agreements --disable-interactivity
  if ($LASTEXITCODE -ne 0) { throw "winget couldn't install $what (exit code $LASTEXITCODE)." }
  Update-Path
}

# MARK: 1. Prerequisites

Write-Step 'Checking the .NET 10 SDK and Inno Setup'
function Test-DotNet10 {
  if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) { return $false }
  return [bool](& dotnet --list-sdks | Where-Object { $_ -match '^(\d+)\.' -and [int]$Matches[1] -ge 10 })
}
if (-not (Test-DotNet10)) {
  Install-WithWinget 'Microsoft.DotNet.SDK.10' 'the .NET 10 SDK'
  if (-not (Test-DotNet10)) { throw 'The .NET 10 SDK still isn''t found. Open a new PowerShell window and run this again.' }
}
Write-Host "dotnet: $((& dotnet --version))"

function Find-Iscc {
  $command = Get-Command ISCC.exe -ErrorAction SilentlyContinue
  if ($command) { return $command.Source }
  $places = @("$env:LOCALAPPDATA\Programs\Inno Setup 6", "${env:ProgramFiles(x86)}\Inno Setup 6", "$env:ProgramFiles\Inno Setup 6")
  foreach ($place in $places) {
    $candidate = Join-Path $place 'ISCC.exe'
    if (Test-Path $candidate) { return $candidate }
  }
  return $null
}
$iscc = Find-Iscc
if (-not $iscc) {
  Install-WithWinget 'JRSoftware.InnoSetup' 'Inno Setup 6'
  $iscc = Find-Iscc
  if (-not $iscc) { throw 'Inno Setup was installed, but ISCC.exe isn''t found. Open a new PowerShell window and run this again.' }
}
Write-Host "Inno Setup: $iscc"

# The one version line: MARKETING_VERSION in project.yml (what windows\tools\version.ps1 reads).
$match = Select-String -Path (Join-Path $repo 'project.yml') -Pattern '^\s*MARKETING_VERSION:\s*"?(\d+\.\d+\.\d+)' | Select-Object -First 1
if (-not $match) { throw 'No MARKETING_VERSION in project.yml' }
$version = $match.Matches[0].Groups[1].Value
Write-Host "Bambu Bar $version for $rid"

# MARK: 2. Publish

Write-Step "Publishing the app into $stage"
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
Push-Location (Join-Path $repo 'windows')
try {
  & dotnet publish src/BambuBar.Windows -c Release -r $rid -o $stage
  if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed (exit code $LASTEXITCODE)." }
} finally { Pop-Location }

# MARK: 3. FFmpeg

$dlls = 'avcodec-63.dll', 'avutil-61.dll', 'swscale-10.dll'
function Test-FFmpegFolder([string] $folder) {
  if (-not $folder -or -not (Test-Path $folder)) { return $false }
  foreach ($dll in $dlls) { if (-not (Test-Path (Join-Path $folder $dll))) { return $false } }
  return $true
}

function Get-WslDistro {
  if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) { return $null }
  if ($WslDistro) { return $WslDistro }
  # wsl -l prints UTF-16: drop the NULs Windows PowerShell leaves in.
  $names = & wsl.exe --list --quiet 2>$null | ForEach-Object { ($_ -replace "`0", '').Trim() } | Where-Object { $_ }
  return $names | Where-Object { $_ -notlike 'docker-desktop*' } | Select-Object -First 1
}

function Build-FFmpegInWsl([string] $distro) {
  $script = (& wsl.exe -d $distro -- wslpath -a ((Join-Path $repo 'windows\ffmpeg\build.sh') -replace '\\', '/')) -join ''
  $outWsl = (& wsl.exe -d $distro -- wslpath -a (((Join-Path $Out 'ffmpeg') -replace '\\', '/'))) -join ''
  $wslHome = (& wsl.exe -d $distro -- printenv HOME) -join ''
  if (-not $script -or -not $outWsl -or -not $wslHome) { throw "Couldn't map the paths into WSL ($distro)." }
  # The work folder (downloads, toolchain) lives in WSL's own file system: faster, and outside the repository.
  & wsl.exe -d $distro -- bash $script "$wslHome/bambu-bar-ffmpeg-work" $outWsl $rid | Out-Host
  if ($LASTEXITCODE -ne 0) {
    throw "Building FFmpeg in WSL ($distro) failed. It needs curl, tar, xz, make and a C compiler there: " +
      "wsl -d $distro -- sudo apt install -y curl xz-utils make build-essential. Or pass -FFmpeg <folder>."
  }
  return (Join-Path $Out "ffmpeg\$rid")
}

function Get-FFmpegFromRelease {
  $asset = "ffmpeg-$rid.zip"
  $url = "https://github.com/$fork/releases/latest/download/$asset"
  $zip = Join-Path $Out $asset
  $folder = Join-Path $Out "ffmpeg-release\$rid"
  Write-Host "Downloading $url"
  Invoke-WebRequest $url -OutFile $zip -UseBasicParsing
  # The release lists each asset's SHA-256 in SHA256SUMS.txt.
  $sums = (Invoke-WebRequest "https://github.com/$fork/releases/latest/download/SHA256SUMS.txt" -UseBasicParsing).Content
  if ($sums -is [byte[]]) { $sums = [Text.Encoding]::UTF8.GetString($sums) }
  $line = ($sums -split "`n") | Where-Object { $_ -match "\s\*?$([regex]::Escape($asset))\s*$" } | Select-Object -First 1
  if (-not $line) { throw "SHA256SUMS.txt of the latest release has no $asset." }
  $expected = ($line -split '\s+')[0].ToLowerInvariant()
  $actual = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($actual -ne $expected) { throw "$asset has SHA-256 $actual, the release says $expected." }
  if (Test-Path $folder) { Remove-Item -Recurse -Force $folder }
  Expand-Archive $zip -DestinationPath $folder
  return $folder
}

Write-Step 'Adding FFmpeg (camera)'
if ($FFmpeg) {
  if (-not (Test-FFmpegFolder $FFmpeg)) { throw "$FFmpeg doesn't have $($dlls -join ', ')." }
  $ffmpegFolder = $FFmpeg
} elseif ($distro = Get-WslDistro) {
  Write-Host "Building the minimal FFmpeg in WSL ($distro); the first time downloads its source and toolchain, a few minutes."
  $ffmpegFolder = Build-FFmpegInWsl $distro
} else {
  Write-Host 'WSL isn''t installed, so FFmpeg is taken from the latest release instead of built here.'
  $ffmpegFolder = Get-FFmpegFromRelease
}
if (-not (Test-FFmpegFolder $ffmpegFolder)) { throw "$ffmpegFolder doesn't have $($dlls -join ', ')." }
$target = Join-Path $stage 'ffmpeg'
New-Item -ItemType Directory -Force $target | Out-Null
Copy-Item (Join-Path $ffmpegFolder '*') $target
Get-ChildItem $target | ForEach-Object { '  {0,-16} {1,10:N0} bytes' -f $_.Name, $_.Length }

# MARK: 4. Notices

Write-Step 'Third-party notices'
$pwsh = Get-Command pwsh -ErrorAction SilentlyContinue
if ($pwsh) {
  & $pwsh.Source -NoProfile -File (Join-Path $repo 'windows\installer\notices.ps1') -App $stage
  if ($LASTEXITCODE -ne 0) { throw "notices.ps1 failed (exit code $LASTEXITCODE)." }
} else {
  Write-Host 'Skipped: notices.ps1 needs PowerShell 7 (winget install Microsoft.PowerShell). The installer works without THIRD-PARTY-NOTICES.txt.'
}

# MARK: 5. Installer

Write-Step 'Building the installer'
New-Item -ItemType Directory -Force $installerOut | Out-Null
& $iscc /Q "/DAppVersion=$version" "/DArch=$Arch" "/DSourceDir=$stage" "/DOutputDir=$installerOut" (Join-Path $repo 'windows\installer\BambuBar.iss')
if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed (exit code $LASTEXITCODE)." }
$installer = Join-Path $installerOut "Bambu-Bar-Build-$version-windows-$Arch.exe"
$hash = (Get-FileHash $installer -Algorithm SHA256).Hash.ToLowerInvariant()

Write-Host ''
Write-Host 'Done. Run the installer to install or update Bambu Bar Build:' -ForegroundColor Green
Write-Host "  $installer"
Write-Host "  $([math]::Round((Get-Item $installer).Length / 1MB, 1)) MB, SHA-256 $hash"
