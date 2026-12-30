# Build, package and verify the Windows x64 release. No local config or credentials are bundled.
$ErrorActionPreference = 'Stop'
function Get-BudiveVersion([string]$Executable) {
    $output = (& $Executable --version | Out-String).Trim()
    if ($LASTEXITCODE -ne 0) { throw "Version check failed: $Executable" }
    $match = [regex]::Match($output, '(?m)^\s*\S+\s+(\d+\.\d+\.\d+)\s*$')
    if (!$match.Success) { throw "Expected a stable version from $Executable (output: $output)" }
    return $match.Groups[1].Value
}

Push-Location (Split-Path -Parent $PSScriptRoot)
$temp = Join-Path ([IO.Path]::GetTempPath()) ("budive-package-" + [Guid]::NewGuid().ToString('N'))
try {
    cargo rustc --locked --release -p budive-app --bin budive -j 2 -- -C target-feature=+crt-static
    if ($LASTEXITCODE -ne 0) { throw 'Release build failed' }
    $releaseDir = Join-Path $PWD 'target\release'
    $app = Join-Path $releaseDir 'budive.exe'
    $setup = Join-Path $releaseDir 'BUDIVE-Setup.exe'
    $fullSetup = Join-Path $releaseDir 'BUDIVE-Full-PC-Setup.exe'
    $portable = Join-Path $releaseDir 'BUDIVE-Portable-x64.zip'

    # Verify the compiled Windows PE machine field (AMD64/x64).
    $stream = [IO.File]::OpenRead($app)
    try {
        $reader = [IO.BinaryReader]::new($stream)
        if ($reader.ReadUInt16() -ne 0x5a4d) { throw 'Expected a Windows PE executable' }
        $stream.Position = 0x3c
        $stream.Position = $reader.ReadUInt32()
        if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne 0x8664) {
            throw 'Expected a Windows x64 executable'
        }
    } finally {
        $stream.Dispose()
    }

    Copy-Item -LiteralPath $app -Destination $setup -Force
    Copy-Item -LiteralPath $app -Destination $fullSetup -Force
    $version = Get-BudiveVersion $app
    if ((Get-BudiveVersion $fullSetup) -ne $version) { throw 'Full PC setup version mismatch' }
    & $fullSetup pc-setup --help
    if ($LASTEXITCODE -ne 0) { throw 'Full PC setup CLI smoke test failed' }
    if ((Get-BudiveVersion $setup) -ne $version) { throw 'Installer version mismatch' }

    $stage = Join-Path $temp 'portable'
    $verify = Join-Path $temp 'verify'
    [void][IO.Directory]::CreateDirectory($stage)
    Copy-Item -LiteralPath $app -Destination (Join-Path $stage 'budive.exe')
    Copy-Item -LiteralPath 'LICENSE' -Destination (Join-Path $stage 'LICENSE.txt')
    Copy-Item -LiteralPath 'assets/fonts/Inter-LICENSE.txt' -Destination (Join-Path $stage 'Inter-LICENSE.txt')
    @"
BUDIVE $version - Windows x64 portable (no installer required)
1. Extract the entire ZIP to a folder you control.
2. Quit any running BUDIVE instance, including its tray icon.
3. Open budive.exe and follow the welcome screen.
For automatic local setup, close BUDIVE and run: budive.exe pc-setup --always-listen --mouse-control --launch
Local model, mic and screen check: budive.exe pc-check --mic --screen

Provider sign-in and optional voice/AI model downloads are configured in the app.
The ZIP does not contain models, credentials, or user data.
Settings and downloaded models still use the normal per-user Windows AppData folders.
This executable is unsigned. Verify the SHA-256 checksum from the release.
Source and documentation: https://github.com/kanwarjotsahota01-a11y/BUDIVE
"@ | Set-Content -LiteralPath (Join-Path $stage 'README.txt') -Encoding utf8

    Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $portable -CompressionLevel Optimal -Force
    Expand-Archive -LiteralPath $portable -DestinationPath $verify
    $extracted = Join-Path $verify 'budive.exe'
    foreach ($file in @('budive.exe', 'README.txt', 'LICENSE.txt', 'Inter-LICENSE.txt')) {
        if (!(Test-Path -LiteralPath (Join-Path $verify $file) -PathType Leaf)) {
            throw "Portable ZIP missing $file"
        }
    }
    if ((Get-BudiveVersion $extracted) -ne $version) { throw 'Portable version mismatch' }
    $appHash = (Get-FileHash -LiteralPath $app -Algorithm SHA256).Hash
    if ((Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash -ne $appHash -or
        (Get-FileHash -LiteralPath $extracted -Algorithm SHA256).Hash -ne $appHash) {
        throw 'Setup or extracted portable executable differs from the tested build'
    }

    $licenses = (Get-Content -LiteralPath 'LICENSE' -Raw) + [Environment]::NewLine + 'Embedded Inter fonts:' + [Environment]::NewLine + (Get-Content -LiteralPath 'assets/fonts/Inter-LICENSE.txt' -Raw)
    Set-Content -LiteralPath (Join-Path $releaseDir 'BUDIVE-LICENSES.txt') -Value $licenses -Encoding utf8
    $files = @('BUDIVE-Setup.exe', 'BUDIVE-Full-PC-Setup.exe', 'BUDIVE-Portable-x64.zip', 'BUDIVE-LICENSES.txt')
    $sums = foreach ($name in $files) {
        $hash = (Get-FileHash -LiteralPath (Join-Path $releaseDir $name) -Algorithm SHA256).Hash.ToLowerInvariant()
        "$hash  $name"
    }
    Set-Content -LiteralPath (Join-Path $releaseDir 'SHA256SUMS-Windows.txt') -Value $sums -Encoding ascii
    Set-Content -LiteralPath (Join-Path $releaseDir 'tag.txt') -Value "v$version" -Encoding ascii
    Write-Output "Packaged and verified BUDIVE v$version for Windows x64."
    $sums | Write-Output
} finally {
    if (Test-Path -LiteralPath $temp) {
        Remove-Item -LiteralPath $temp -Recurse -Force
    }
    Pop-Location
}
