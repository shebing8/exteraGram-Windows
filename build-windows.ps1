[CmdletBinding()]
param(
    [string]$ApiId = '',
    [string]$ApiHash = '',
    [switch]$Incremental,
    [switch]$PrepareOnly,
    [switch]$SkipToolInstall
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if ($Incremental -and $PrepareOnly) {
    throw 'Incremental and PrepareOnly cannot be used together.'
}

$repoRoot = $PSScriptRoot
$telegramPath = Join-Path $repoRoot 'Telegram'
$buildRoot = Split-Path -Parent $repoRoot
$prepareScript = Join-Path $telegramPath 'build\prepare\win.bat'
$buildScript = Join-Path $repoRoot 'tools\extera_build_debug.ps1'
if (-not (Test-Path -LiteralPath $prepareScript -PathType Leaf)) {
    throw 'This script must be run from a complete ExteraGram Windows clone.'
}

function Refresh-ProcessPath {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$machine;$user"
}

function Find-Python310 {
    $launcher = Get-Command py.exe -ErrorAction SilentlyContinue
    if ($launcher) {
        $candidate = & $launcher.Source -3.10 -c 'import sys; print(sys.executable)' 2>$null
        if (($LASTEXITCODE -eq 0) -and $candidate) {
            return $candidate.Trim()
        }
    }
    $python = Get-Command python.exe -ErrorAction SilentlyContinue
    if ($python) {
        $version = & $python.Source -c 'import sys; print("%d.%d" % sys.version_info[:2])'
        if ($version.Trim() -eq '3.10') {
            return $python.Source
        }
    }
    return ''
}

function Find-VsDevCmd {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswhere -PathType Leaf)) {
        return ''
    }
    $installationPath = & $vswhere -latest -products * `
        -requires Microsoft.VisualStudio.Component.VC.14.44.17.14.x86.x64 `
        -property installationPath
    if (-not $installationPath) {
        return ''
    }
    $candidate = Join-Path $installationPath 'Common7\Tools\VsDevCmd.bat'
    if (Test-Path -LiteralPath $candidate -PathType Leaf) {
        return $candidate
    }
    return ''
}

function Require-Winget {
    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $winget) {
        throw 'winget is required for automatic tool installation. Install Microsoft App Installer, or rerun with the tools already installed.'
    }
    return $winget.Source
}

function Install-WingetPackage([string]$Id) {
    $winget = Require-Winget
    Write-Host "Installing $Id ..."
    & $winget install --exact --id $Id --silent `
        --accept-package-agreements --accept-source-agreements `
        --disable-interactivity
    if ($LASTEXITCODE -ne 0) {
        throw "winget could not install $Id (exit code $LASTEXITCODE)."
    }
    Refresh-ProcessPath
}

function Install-VisualStudioBuildTools {
    $installer = Join-Path ([IO.Path]::GetTempPath()) 'extera-vs-buildtools-2026.exe'
    Write-Host 'Downloading Visual Studio 2026 Build Tools bootstrapper ...'
    try {
        Invoke-WebRequest `
            -Uri 'https://aka.ms/vs/18/stable/vs_buildtools.exe' `
            -UseBasicParsing `
            -OutFile $installer
        $arguments = @(
            '--quiet',
            '--wait',
            '--norestart',
            '--nocache',
            '--add', 'Microsoft.VisualStudio.Workload.VCTools',
            '--add', 'Microsoft.VisualStudio.Component.Windows11SDK.26100',
            '--add', 'Microsoft.VisualStudio.Component.VC.14.44.17.14.x86.x64',
            '--add', 'Microsoft.VisualStudio.Component.VC.14.44.17.14.ATL'
        )
        $process = Start-Process -FilePath $installer -ArgumentList $arguments `
            -Verb RunAs -Wait -PassThru
        if ($process.ExitCode -eq 3010) {
            throw 'Visual Studio Build Tools was installed. Restart Windows, then run this script again.'
        }
        if ($process.ExitCode -ne 0) {
            throw "Visual Studio Build Tools installation failed with exit code $($process.ExitCode)."
        }
    } finally {
        Remove-Item -LiteralPath $installer -Force -ErrorAction SilentlyContinue
    }
}

Write-Host 'ExteraGram Windows one-stop Debug build'
Write-Host "Repository: $repoRoot"
Write-Host "Dependency root: $buildRoot"

if (-not (Get-Command git.exe -ErrorAction SilentlyContinue)) {
    if ($SkipToolInstall) {
        throw 'Git was not found.'
    }
    Install-WingetPackage 'Git.Git'
}
if (-not (Test-Path -LiteralPath (Join-Path $repoRoot '.git'))) {
    throw 'Git metadata is missing. Use git clone --recursive; GitHub source ZIP files cannot contain the required submodule commits.'
}

if (-not (Get-Command cmake.exe -ErrorAction SilentlyContinue)) {
    if ($SkipToolInstall) {
        throw 'CMake was not found.'
    }
    Install-WingetPackage 'Kitware.CMake'
}
if (-not (Get-Command ninja.exe -ErrorAction SilentlyContinue)) {
    if ($SkipToolInstall) {
        throw 'Ninja was not found.'
    }
    Install-WingetPackage 'Ninja-build.Ninja'
}

$pythonExe = Find-Python310
if (-not $pythonExe) {
    if ($SkipToolInstall) {
        throw 'Python 3.10 was not found.'
    }
    Install-WingetPackage 'Python.Python.3.10'
    $pythonExe = Find-Python310
}
if (-not $pythonExe) {
    throw 'Python 3.10 installation completed, but python.exe could not be located. Open a new PowerShell window and rerun the script.'
}

$vsDevCmd = Find-VsDevCmd
if (-not $vsDevCmd) {
    if ($SkipToolInstall) {
        throw 'Visual Studio 2026 Build Tools with MSVC 14.44 was not found.'
    }
    Install-VisualStudioBuildTools
    $vsDevCmd = Find-VsDevCmd
}
if (-not $vsDevCmd) {
    throw 'Visual Studio Build Tools installation completed, but MSVC 14.44 could not be located. Restart Windows and rerun the script.'
}

Write-Host 'Synchronizing Git submodules ...'
& git.exe -C $repoRoot submodule sync --recursive
if ($LASTEXITCODE -ne 0) {
    throw 'Could not synchronize Git submodules.'
}
& git.exe -C $repoRoot submodule update --init --recursive
if ($LASTEXITCODE -ne 0) {
    throw 'Could not initialize Git submodules.'
}

New-Item -ItemType Directory -Path (Join-Path $buildRoot 'Libraries') -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $buildRoot 'ThirdParty') -Force | Out-Null

if (-not $Incremental) {
    Write-Host 'Preparing Telegram Desktop third-party libraries. The first run can take a long time ...'
    $pythonDirectory = Split-Path -Parent $pythonExe
    $commandFile = Join-Path ([IO.Path]::GetTempPath()) ("extera-prepare-{0}.cmd" -f [guid]::NewGuid())
    try {
        [IO.File]::WriteAllLines($commandFile, @(
            '@echo off',
            "call `"$vsDevCmd`" -arch=amd64 -host_arch=amd64 -vcvars_ver=14.44",
            'if not "%errorlevel%"=="0" exit /b 1',
            'set "Platform=x64"',
            "set `"PATH=$pythonDirectory;%PATH%`"",
            "call `"$prepareScript`" skip-release",
            'if not "%errorlevel%"=="0" exit /b 1'
        ), [Text.Encoding]::ASCII)
        & $env:ComSpec /d /c $commandFile
        if ($LASTEXITCODE -ne 0) {
            throw "Dependency preparation failed with exit code $LASTEXITCODE."
        }
    } finally {
        Remove-Item -LiteralPath $commandFile -Force -ErrorAction SilentlyContinue
    }
}

if ($PrepareOnly) {
    Write-Host 'Dependencies are ready. Rerun without -PrepareOnly to build Telegram.exe.'
    exit 0
}

if (-not $Incremental) {
    $resolvedApiId = if ($ApiId) { $ApiId } else { $env:TDESKTOP_API_ID }
    $resolvedApiHash = if ($ApiHash) { $ApiHash } else { $env:TDESKTOP_API_HASH }
    if (-not $resolvedApiId) {
        $resolvedApiId = Read-Host 'Telegram api_id'
    }
    if (-not $resolvedApiHash) {
        $secureHash = Read-Host 'Telegram api_hash' -AsSecureString
        $resolvedApiHash = [Net.NetworkCredential]::new('', $secureHash).Password
    }
    if ((-not [regex]::IsMatch($resolvedApiId, '^[0-9]{5,12}$')) -or
            (-not [regex]::IsMatch($resolvedApiHash, '^[a-fA-F0-9]{32}$'))) {
        throw 'api_id or api_hash has an invalid format.'
    }
}

$hadApiId = Test-Path Env:TDESKTOP_API_ID
$hadApiHash = Test-Path Env:TDESKTOP_API_HASH
$previousApiId = $env:TDESKTOP_API_ID
$previousApiHash = $env:TDESKTOP_API_HASH
try {
    if (-not $Incremental) {
        $env:TDESKTOP_API_ID = $resolvedApiId
        $env:TDESKTOP_API_HASH = $resolvedApiHash
    }
    if ($Incremental) {
        & $buildScript `
            -VsDevCmd $vsDevCmd `
            -PythonExe $pythonExe `
            -SkipConfigure
    } else {
        & $buildScript `
            -VsDevCmd $vsDevCmd `
            -PythonExe $pythonExe
    }
    if ($LASTEXITCODE -ne 0) {
        throw "Telegram Debug build failed with exit code $LASTEXITCODE."
    }
} finally {
    if ($hadApiId) {
        $env:TDESKTOP_API_ID = $previousApiId
    } else {
        Remove-Item -LiteralPath Env:TDESKTOP_API_ID -ErrorAction SilentlyContinue
    }
    if ($hadApiHash) {
        $env:TDESKTOP_API_HASH = $previousApiHash
    } else {
        Remove-Item -LiteralPath Env:TDESKTOP_API_HASH -ErrorAction SilentlyContinue
    }
}

$output = Join-Path $repoRoot 'out\Debug\Telegram.exe'
if (-not (Test-Path -LiteralPath $output -PathType Leaf)) {
    throw "Build completed but the executable was not found: $output"
}
Write-Host "Done: $output"
