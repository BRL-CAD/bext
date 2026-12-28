[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]] $CMakeArguments
)

$ErrorActionPreference = 'Stop'
$originalPath = $env:PATH
. (Join-Path $PSScriptRoot 'bootstrap/InvokeChecked.ps1')
# Windows PowerShell binds -DNAME:TYPE=value as two remaining arguments.
$forwardedArguments = [Collections.Generic.List[string]]::new()
for ($index = 0; $index -lt $CMakeArguments.Count; ++$index) {
    $argument = $CMakeArguments[$index]
    if ($argument -match '^-D[^:=]+$' -and $index + 1 -lt $CMakeArguments.Count -and
        $CMakeArguments[$index + 1] -match '^(BOOL|FILEPATH|PATH|STRING|INTERNAL|UNINITIALIZED)=') {
        $argument += ':' + $CMakeArguments[++$index]
    }
    $forwardedArguments.Add($argument)
}
$CMakeArguments = $forwardedArguments.ToArray()
$repositoryRoot = $PSScriptRoot
$manifestPath = Join-Path $repositoryRoot 'bootstrap/CMakeSource.txt'
$manifestLines = Get-Content -LiteralPath $manifestPath
function Get-ManifestValue([string] $Name) {
    $line = @($manifestLines | Where-Object { $_ -match "^$([regex]::Escape($Name)) \S+$" })
    if ($line.Count -ne 1) {
        throw "Expected one $Name entry in $manifestPath"
    }
    ($line[0] -split ' +', 2)[1]
}
$cmakeVersion = Get-ManifestValue 'version'
$cmakeTag = Get-ManifestValue 'tag'
$cmakeRevision = Get-ManifestValue 'revision'
$cmakeRepository = Get-ManifestValue 'repository'

function Get-RequestedCompiler {
    foreach ($argument in $CMakeArguments) {
        if ($argument -match '^-DCMAKE_CXX_COMPILER(?::[^=]+)?=(.+)$') { return $Matches[1] }
    }
    foreach ($argument in $CMakeArguments) {
        if ($argument -match '^-DCMAKE_C_COMPILER(?::[^=]+)?=(.+)$') { return $Matches[1] }
    }
    # Build and install commands must use the same host tools as configuration.
    $binaryDirectory = $null
    for ($index = 0; $index -lt $CMakeArguments.Count; ++$index) {
        if ($CMakeArguments[$index] -in @('--build', '--install', '-B') -and
            $index + 1 -lt $CMakeArguments.Count) {
            $binaryDirectory = $CMakeArguments[$index + 1]
        } elseif ($CMakeArguments[$index] -match '^-B(.+)$') {
            $binaryDirectory = $Matches[1]
        }
    }
    if ($binaryDirectory) {
        $cache = Join-Path $binaryDirectory 'CMakeCache.txt'
        if (Test-Path -LiteralPath $cache) {
            $entries = Get-Content -LiteralPath $cache
            foreach ($language in @('CXX', 'C')) {
                $entry = $entries | Where-Object { $_ -match "^CMAKE_${language}_COMPILER:[^=]+=" } | Select-Object -First 1
                if ($entry) { return ($entry -split '=', 2)[1] }
            }
        }
    }
    if ($env:CXX) { return $env:CXX }
    if ($env:CC) { return $env:CC }
}

$requestedCompiler = Get-RequestedCompiler
$toolchain = $env:BEXT_BOOTSTRAP_COMPILER
if (-not $toolchain) {
    if ($requestedCompiler) {
        $compilerName = [IO.Path]::GetFileNameWithoutExtension($requestedCompiler)
        switch -Regex ($compilerName) {
            '^(icx-cl|icx|icpx)$' { $toolchain = 'IntelLLVM'; break }
            '^cl$' { $toolchain = 'MSVC'; break }
            default { throw "Unsupported native bootstrap compiler: $requestedCompiler. For MinGW use bext-cmake.sh in MSYS2 UCRT64." }
        }
    } else {
        $toolchain = 'MSVC'
    }
}
if ($toolchain -notin @('MSVC', 'IntelLLVM')) {
    throw 'BEXT_BOOTSTRAP_COMPILER must be MSVC or IntelLLVM. For MinGW use bext-cmake.sh in MSYS2 UCRT64.'
}
if ($requestedCompiler) {
    $compilerName = [IO.Path]::GetFileNameWithoutExtension($requestedCompiler)
    $expectedCompiler = if ($toolchain -eq 'IntelLLVM') { '^(icx-cl|icx|icpx)$' } else { '^cl$' }
    if ($compilerName -notmatch $expectedCompiler) {
        throw "Requested compiler $requestedCompiler conflicts with bootstrap toolchain $toolchain"
    }
}
$toolchainKey = $toolchain.ToLowerInvariant()
$bootstrapCompiler = $requestedCompiler
if ($toolchain -eq 'IntelLLVM' -and $requestedCompiler -and $compilerName -ne 'icx-cl') {
    $compilerDirectory = Split-Path -Parent $requestedCompiler
    $bootstrapCompiler = if ($compilerDirectory) { Join-Path $compilerDirectory 'icx-cl.exe' } else { 'icx-cl.exe' }
}
$toolsRoot = [IO.Path]::GetFullPath((Join-Path $repositoryRoot 'out/bootstrap-tools'))
$sourceRoot = Join-Path $toolsRoot "cmake-$cmakeVersion-source"
$buildRoot = Join-Path $toolsRoot "cmake-$cmakeVersion-$toolchainKey-build"
$installRoot = Join-Path $toolsRoot "cmake-$cmakeVersion-windows-$toolchainKey"
$cmakeExecutable = Join-Path $installRoot 'bin/cmake.exe'
$ctestExecutable = Join-Path $installRoot 'bin/ctest.exe'
$cpackExecutable = Join-Path $installRoot 'bin/cpack.exe'
$cmcldepsExecutable = Join-Path $installRoot 'bin/cmcldeps.exe'
$runtimeData = Join-Path $installRoot "share/cmake-$($cmakeVersion -replace '\.\d+$', '')"
$stamp = Join-Path $installRoot '.bootstrap-revision'
$intelRuntimeReady = $toolchain -ne 'IntelLLVM' -or
    ((Test-Path -LiteralPath (Join-Path $installRoot 'bin/ninja.exe') -PathType Leaf) -and
     (Test-Path -LiteralPath (Join-Path $installRoot 'bin/libmmd.dll') -PathType Leaf))

function Remove-BootstrapTree([string] $Path) {
    $fullPath = [IO.Path]::GetFullPath($Path)
    $requiredPrefix = $toolsRoot.TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if (-not $fullPath.StartsWith($requiredPrefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to remove path outside bootstrap tools: $fullPath"
    }
    # The destination can be absent on first use, as can the clone after a move.
    if (-not (Test-Path -LiteralPath $fullPath)) { return }
    Get-ChildItem -LiteralPath $fullPath -Recurse -Force | ForEach-Object {
        if ($_.IsReadOnly) { $_.IsReadOnly = $false }
        if ($_.Attributes -match "Hidden") { $_.Attributes = $_.Attributes -bxor [System.IO.FileAttributes]::Hidden }
    }
    Remove-Item -LiteralPath $fullPath -Recurse -Force
}

function Invoke-CheckedGit([string[]] $Arguments) {
    Invoke-Checked $gitExecutable $Arguments
}

if (-not $intelRuntimeReady -or -not (Test-Path -LiteralPath $cmakeExecutable) -or
    -not (Test-Path -LiteralPath $ctestExecutable) -or
    -not (Test-Path -LiteralPath $cpackExecutable) -or
    -not (Test-Path -LiteralPath $cmcldepsExecutable) -or
    -not (Test-Path -LiteralPath (Join-Path $runtimeData 'Modules/CMake.cmake') -PathType Leaf) -or
    -not (Test-Path -LiteralPath (Join-Path $runtimeData 'Templates') -PathType Container) -or
    -not (Test-Path -LiteralPath $stamp -PathType Leaf) -or
    (Get-Content -LiteralPath $stamp -Raw) -ne $cmakeRevision) {
    New-Item -ItemType Directory -Force -Path $toolsRoot | Out-Null
    $gitExecutable = (Get-Command git -ErrorAction Stop).Source
    $sourceReady = Test-Path -LiteralPath (Join-Path $sourceRoot 'Source/CMakeVersion.cmake')
    if ($sourceReady) {
        try {
            $actualRevision = (Invoke-CheckedGit @('-C', $sourceRoot, 'rev-parse', 'HEAD')).Trim()
            $sourceReady = $actualRevision -eq $cmakeRevision
        } catch {
            $sourceReady = $false
        }
    }
    if (-not $sourceReady) {
        if ($env:BEXT_BOOTSTRAP_OFFLINE -eq 'ON') {
            throw "Offline bootstrap requires CMake $cmakeRevision at $sourceRoot"
        }
        $cloneRoot = Join-Path $toolsRoot ('clone-' + [guid]::NewGuid().ToString('N'))
        try {
            Invoke-CheckedGit @('clone', '--branch', $cmakeTag, '--depth', '1',
                '--single-branch', $cmakeRepository, $cloneRoot)
            $actualRevision = (Invoke-CheckedGit @('-C', $cloneRoot, 'rev-parse', 'HEAD')).Trim()
            if ($actualRevision -ne $cmakeRevision) {
                throw "CMake tag $cmakeTag resolved to $actualRevision instead of $cmakeRevision"
            }
            Remove-BootstrapTree $sourceRoot
            Move-Item -LiteralPath $cloneRoot -Destination $sourceRoot -Force
        } finally {
            Remove-BootstrapTree $cloneRoot
        }
    }

    if (Test-Path -LiteralPath $stamp) { Remove-Item -LiteralPath $stamp -Force }
    if ($toolchain -eq 'IntelLLVM') {
        $ninjaSource = Join-Path $repositoryRoot 'ninja/ninja'
        $ninjaEntry = Invoke-CheckedGit @('-C', $repositoryRoot, 'ls-tree', 'HEAD', '--', 'ninja/ninja')
        if ($ninjaEntry -notmatch '^160000 commit ([0-9a-f]{40})\s') { throw 'The pinned Ninja submodule revision was not found' }
        $ninjaRevision = $Matches[1]
        $ninjaReady = Test-Path -LiteralPath (Join-Path $ninjaSource 'CMakeLists.txt')
        if ($ninjaReady) {
            $ninjaReady = (Invoke-CheckedGit @('-C', $ninjaSource, 'rev-parse', 'HEAD')).Trim() -eq $ninjaRevision
        }
        if (-not $ninjaReady) {
            if ($env:BEXT_BOOTSTRAP_OFFLINE -eq 'ON') { throw "Offline bootstrap requires Ninja $ninjaRevision at $ninjaSource" }
            Invoke-CheckedGit @('-C', $repositoryRoot, 'submodule', 'update', '--init', '--', 'ninja/ninja')
            if ((Invoke-CheckedGit @('-C', $ninjaSource, 'rev-parse', 'HEAD')).Trim() -ne $ninjaRevision) {
                throw 'Ninja submodule does not match the pinned revision'
            }
        }
    }
    try {
        & (Join-Path $repositoryRoot 'bootstrap/BootstrapCMakeWindows.ps1') `
            -SourceDirectory $sourceRoot -BuildDirectory $buildRoot -InstallDirectory $installRoot `
            -Toolchain $toolchain -CompilerExecutable $bootstrapCompiler
        if ($LASTEXITCODE -ne 0) {
            throw "Native CMake bootstrap failed with exit code $LASTEXITCODE"
        }
        Set-Content -LiteralPath $stamp -Value $cmakeRevision -NoNewline -Encoding Ascii
    } catch {
        $env:PATH = $originalPath
        throw
    }
}

$originalPreference = $ErrorActionPreference
try {
    if ($toolchain -eq 'IntelLLVM') {
        $env:PATH = (Join-Path $installRoot 'bin') + [IO.Path]::PathSeparator + $env:PATH
        $isConfigure = -not (@($CMakeArguments | Where-Object {
            $_ -match '^--(build|install|version|list-presets|workflow|open|find-package|system-information)(=|$)' -or
            $_ -match '^--help' -or $_ -match '^-[EP]'
        }).Count)
        if ($isConfigure) {
            $CMakeArguments += "-DCMAKE_PROJECT_INCLUDE_BEFORE:FILEPATH=$(Join-Path $repositoryRoot 'CMake/WindowsIntelLLVM.cmake')"
            if (-not (@($CMakeArguments | Where-Object { $_ -match '^-G' }).Count)) {
                $CMakeArguments += @('-G', 'Ninja')
            }
            $configureCompiler = if ($bootstrapCompiler) { $bootstrapCompiler } else { 'icx-cl' }
            foreach ($language in @('C', 'CXX')) {
                if (-not (@($CMakeArguments | Where-Object { $_ -match "^-DCMAKE_${language}_COMPILER[:=]" }).Count)) {
                    $CMakeArguments += "-DCMAKE_${language}_COMPILER=$configureCompiler"
                }
            }
        }
    }
    $ErrorActionPreference = 'Continue'
    & $cmakeExecutable @CMakeArguments
    $result = $LASTEXITCODE
} finally {
    $env:PATH = $originalPath
    $ErrorActionPreference = $originalPreference
}
exit $result
