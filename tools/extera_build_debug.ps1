param(
    [string]$CredentialsHtml = '',
    [string]$ApiId = '',
    [string]$ApiHash = '',
    [string]$VsDevCmd = '',
    [string]$PythonExe = '',
    [switch]$ConfigureOnly,
    [switch]$SkipConfigure
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if ($ConfigureOnly -and $SkipConfigure) {
    throw 'ConfigureOnly and SkipConfigure cannot be used together.'
}
$needsCredentials = -not $SkipConfigure
$resolvedApiId = if ($ApiId) { $ApiId } else { $env:TDESKTOP_API_ID }
$resolvedApiHash = if ($ApiHash) { $ApiHash } else { $env:TDESKTOP_API_HASH }
if ($needsCredentials -and (-not $resolvedApiId) -and (-not $resolvedApiHash)) {
    if ($CredentialsHtml) {
        if (-not (Test-Path -LiteralPath $CredentialsHtml -PathType Leaf)) {
            throw "Credentials HTML was not found: $CredentialsHtml"
        }
    } else {
        $desktop = [Environment]::GetFolderPath('Desktop')
        $credentialFiles = @(
            Get-ChildItem -LiteralPath $desktop -Filter '*.htm' -File |
                Where-Object {
                    $text = [IO.File]::ReadAllText($_.FullName)
                    [regex]::IsMatch($text, '(?is)api_id.{0,500}?[0-9]{5,12}') -and
                        [regex]::IsMatch($text, '(?is)api_hash.{0,500}?[a-fA-F0-9]{32}')
                }
        )
        if ($credentialFiles.Count -eq 1) {
            $CredentialsHtml = $credentialFiles[0].FullName
        }
    }
    if ($CredentialsHtml) {
        $source = [IO.File]::ReadAllText($CredentialsHtml)
        $apiIds = @(
            [regex]::Matches($source, '(?is)api_id.{0,500}?([0-9]{5,12})') |
                ForEach-Object { $_.Groups[1].Value } |
                Select-Object -Unique
        )
        $apiHashes = @(
            [regex]::Matches($source, '(?is)api_hash.{0,500}?([a-fA-F0-9]{32})') |
                ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() } |
                Select-Object -Unique
        )
        if (($apiIds.Count -eq 1) -and ($apiHashes.Count -eq 1)) {
            $resolvedApiId = $apiIds[0]
            $resolvedApiHash = $apiHashes[0]
        }
    }
}
if ($needsCredentials -and
        ((-not [regex]::IsMatch($resolvedApiId, '^[0-9]{5,12}$')) -or
        (-not [regex]::IsMatch($resolvedApiHash, '^[a-fA-F0-9]{32}$')))) {
    throw 'Provide a valid api_id and api_hash through parameters, environment variables, or -CredentialsHtml.'
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$telegramPath = Join-Path $repoRoot 'Telegram'
$buildPath = Join-Path $repoRoot 'out'
$VsDevCmd = if ($VsDevCmd) { $VsDevCmd } else { $env:EXTERA_VSDEVCMD }
if (-not $VsDevCmd) {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (Test-Path -LiteralPath $vswhere -PathType Leaf) {
        $installationPath = & $vswhere -latest -products * `
            -requires Microsoft.VisualStudio.Component.VC.14.44.17.14.x86.x64 `
            -property installationPath
        if ($installationPath) {
            $VsDevCmd = Join-Path $installationPath 'Common7\Tools\VsDevCmd.bat'
        }
    }
}
if (-not (Test-Path -LiteralPath $VsDevCmd -PathType Leaf)) {
    throw 'Visual Studio 2026 Build Tools with MSVC 14.44 was not found. Run build-windows.ps1 first.'
}

$PythonExe = if ($PythonExe) { $PythonExe } else { $env:EXTERA_PYTHON_EXE }
if (-not $PythonExe) {
    $launcher = Get-Command py.exe -ErrorAction SilentlyContinue
    if ($launcher) {
        $candidate = & $launcher.Source -3.10 -c 'import sys; print(sys.executable)' 2>$null
        if ($LASTEXITCODE -eq 0) {
            $PythonExe = $candidate.Trim()
        }
    }
}
if (-not $PythonExe) {
    $candidate = Get-Command python.exe -ErrorAction SilentlyContinue
    if ($candidate) {
        $version = & $candidate.Source -c 'import sys; print("%d.%d" % sys.version_info[:2])'
        if ($version.Trim() -eq '3.10') {
            $PythonExe = $candidate.Source
        }
    }
}
if (-not (Test-Path -LiteralPath $PythonExe -PathType Leaf)) {
    throw 'Python 3.10 was not found. Run build-windows.ps1 first.'
}
$pythonPath = Split-Path -Parent $PythonExe

# The localized MSVC /showIncludes output can miss this private-layout dependency.
# Both files instantiate make_shared<Media::Streaming::Reader>, so force only those
# translation units to rebuild when the Reader header is newer than their objects.
if (-not $ConfigureOnly) {
    $readerHeader = Get-Item -LiteralPath (Join-Path $telegramPath 'SourceFiles\media\streaming\media_streaming_reader.h')
    $readerAllocations = @(
        @{
            Source = Join-Path $telegramPath 'SourceFiles\data\data_streaming.cpp'
            Object = Join-Path $buildPath 'Telegram\CMakeFiles\Telegram.dir\Debug\SourceFiles\data\data_streaming.cpp.obj'
        },
        @{
            Source = Join-Path $telegramPath 'SourceFiles\media\streaming\media_streaming_document.cpp'
            Object = Join-Path $buildPath 'Telegram\CMakeFiles\Telegram.dir\Debug\SourceFiles\media\streaming\media_streaming_document.cpp.obj'
        }
    )
    foreach ($allocation in $readerAllocations) {
        if ((Test-Path -LiteralPath $allocation.Object -PathType Leaf) -and
                ($readerHeader.LastWriteTimeUtc -gt (Get-Item -LiteralPath $allocation.Object).LastWriteTimeUtc)) {
            [IO.File]::SetLastWriteTimeUtc($allocation.Source, [DateTime]::UtcNow)
            Write-Host "Reader layout changed; scheduling a focused rebuild of $([IO.Path]::GetFileName($allocation.Source))."
        }
    }

    # The generated language key count is not tracked as a dependency of this
    # translation unit. Rebuild just it when lang.strings changes so its vector
    # sizes and generated key indexes cannot drift apart in Debug builds.
    $langStrings = Get-Item -LiteralPath (Join-Path $telegramPath 'Resources\langs\lang.strings')
    $langSource = Get-Item -LiteralPath (Join-Path $telegramPath 'SourceFiles\lang\lang_instance.cpp')
    $langObjectPath = Join-Path $buildPath 'Telegram\CMakeFiles\Telegram.dir\Debug\SourceFiles\lang\lang_instance.cpp.obj'
    if ((Test-Path -LiteralPath $langObjectPath -PathType Leaf) -and
            ($langStrings.LastWriteTimeUtc -gt (Get-Item -LiteralPath $langObjectPath).LastWriteTimeUtc)) {
        [IO.File]::SetLastWriteTimeUtc($langSource.FullName, [DateTime]::UtcNow)
        Write-Host 'Language keys changed; scheduling a focused rebuild of lang_instance.cpp.'
    }
}

$commands = @(
    "call `"$vsDevCmd`" -arch=amd64 -host_arch=amd64 -vcvars_ver=14.44",
    'if not "%errorlevel%"=="0" exit /b 1',
    'set "Platform=x64"',
    "set `"PATH=$pythonPath;%PATH%`""
)
if (-not $SkipConfigure) {
    $commands += "cd /d `"$telegramPath`""
    $commands += 'call configure.bat force "-GNinja Multi-Config" -DTDESKTOP_API_ID=%TDESKTOP_API_ID% -DTDESKTOP_API_HASH=%TDESKTOP_API_HASH%'
    $commands += 'if not "%errorlevel%"=="0" exit /b 1'
}
if (-not $ConfigureOnly) {
    $commands += "cmake --build `"$buildPath`" --config Debug --target Telegram"
    $commands += 'if not "%errorlevel%"=="0" exit /b 1'
}

if ($needsCredentials) {
    Write-Host 'Credentials validated. Values are intentionally hidden.'
}
if ($ConfigureOnly) {
    Write-Host 'Configuring the 64-bit Debug-capable build tree...'
} elseif ($SkipConfigure) {
    Write-Host 'Running an incremental Telegram Debug build...'
} else {
    Write-Host 'Configuring, then building Telegram Debug...'
}

$commandFile = Join-Path ([IO.Path]::GetTempPath()) ("extera-build-{0}.cmd" -f [guid]::NewGuid())
$exitCode = 1
$hadApiId = Test-Path Env:TDESKTOP_API_ID
$hadApiHash = Test-Path Env:TDESKTOP_API_HASH
$previousApiId = $env:TDESKTOP_API_ID
$previousApiHash = $env:TDESKTOP_API_HASH
if ($needsCredentials) {
    $env:TDESKTOP_API_ID = $resolvedApiId
    $env:TDESKTOP_API_HASH = $resolvedApiHash
}
try {
    [IO.File]::WriteAllLines(
        $commandFile,
        @('@echo off') + $commands,
        [Text.Encoding]::ASCII)
    & $env:ComSpec /d /c $commandFile
    $exitCode = $LASTEXITCODE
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
    Remove-Item -LiteralPath $commandFile -Force -ErrorAction SilentlyContinue
}
if ($exitCode -ne 0) {
    throw "Debug build command failed with exit code $exitCode."
}
if ((-not $SkipConfigure) -and
        (-not (Test-Path -LiteralPath (Join-Path $buildPath 'CMakeCache.txt') -PathType Leaf))) {
    throw 'Configure command returned success but did not generate CMakeCache.txt.'
}

if (-not $ConfigureOnly) {
    $exePath = Join-Path $buildPath 'Debug\Telegram.exe'
    if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) {
        throw "Build completed but Telegram.exe was not found: $exePath"
    }
    $exe = Get-Item -LiteralPath $exePath
    Write-Host "Debug executable ready: $($exe.FullName) ($($exe.Length) bytes)"
}
