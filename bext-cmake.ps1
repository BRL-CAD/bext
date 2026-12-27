[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]] $CMakeArguments
)

$ErrorActionPreference = 'Stop'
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

$toolsRoot = [IO.Path]::GetFullPath((Join-Path $repositoryRoot 'out/bootstrap-tools'))
$sourceRoot = Join-Path $toolsRoot "cmake-$cmakeVersion-source"
$buildRoot = Join-Path $toolsRoot "cmake-$cmakeVersion-msvc-build"
$installRoot = Join-Path $toolsRoot "cmake-$cmakeVersion-windows-msvc"
$cmakeExecutable = Join-Path $installRoot 'bin/cmake.exe'
$ctestExecutable = Join-Path $installRoot 'bin/ctest.exe'
$cpackExecutable = Join-Path $installRoot 'bin/cpack.exe'
$cmcldepsExecutable = Join-Path $installRoot 'bin/cmcldeps.exe'
$runtimeData = Join-Path $installRoot "share/cmake-$($cmakeVersion -replace '\.\d+$', '')"
$stamp = Join-Path $installRoot '.bootstrap-revision'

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
    $output = & $gitExecutable @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "git failed with exit code $LASTEXITCODE"
    }
    $output
}

if (-not (Test-Path -LiteralPath $cmakeExecutable) -or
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
    & (Join-Path $repositoryRoot 'bootstrap/BootstrapCMakeMSVC.ps1') `
        -SourceDirectory $sourceRoot -BuildDirectory $buildRoot -InstallDirectory $installRoot
    if ($LASTEXITCODE -ne 0) {
        throw "Native CMake bootstrap failed with exit code $LASTEXITCODE"
    }
    Set-Content -LiteralPath $stamp -Value $cmakeRevision -NoNewline -Encoding Ascii
}

& $cmakeExecutable @CMakeArguments
exit $LASTEXITCODE
