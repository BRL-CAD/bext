[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)] [string] $SourceDirectory,
    [Parameter(Mandatory = $true)] [string] $BuildDirectory,
    [Parameter(Mandatory = $true)] [string] $CompilerExecutable
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'InvokeChecked.ps1')
$CompilerExecutable = (Get-Command $CompilerExecutable -ErrorAction Stop).Source
$sourceRoot = [IO.Path]::GetFullPath($SourceDirectory)
$buildRoot = [IO.Path]::GetFullPath($BuildDirectory)
$project = Get-Content -LiteralPath (Join-Path $sourceRoot 'CMakeLists.txt') -Raw

function Get-SourceGroup([string] $Pattern, [string] $RequiredSource) {
    $groups = @([regex]::Matches($project, $Pattern, 'Singleline') | Where-Object {
        $_.Groups['sources'].Value.Contains($RequiredSource)
    })
    if ($groups.Count -ne 1) { throw "Expected one Ninja source group containing $RequiredSource" }
    [regex]::Matches($groups[0].Groups['sources'].Value, 'src/[A-Za-z0-9_./-]+\.(cc|c)\b') |
        ForEach-Object { $_.Value }
}

# Use the pinned project's generated lexers; neither Python nor re2c is needed.
$sources = @(
    Get-SourceGroup 'add_library\(libninja OBJECT(?<sources>.*?)\)' 'src/build.cc'
    Get-SourceGroup 'target_sources\(libninja PRIVATE(?<sources>.*?)\)' 'src/subprocess-win32.cc'
    Get-SourceGroup 'add_library\(libninja-re2c OBJECT(?<sources>.*?)\)' 'src/depfile_parser.cc'
    Get-SourceGroup 'add_executable\(ninja(?<sources>.*?)\)' 'src/ninja.cc'
)
if (@($sources | Group-Object | Where-Object Count -gt 1).Count) { throw 'Ninja source groups overlap' }
New-Item -ItemType Directory -Force -Path $buildRoot | Out-Null
$executable = Join-Path $buildRoot 'ninja.exe'
$arguments = [Collections.Generic.List[string]]::new()
foreach ($argument in @('/nologo', '/TP', '/O2', '/EHsc', '/std:c++17', '/MT',
        '/DNDEBUG', '/DNOMINMAX', '/D_CRT_SECURE_NO_WARNINGS', '-fuse-ld=lld')) {
    $arguments.Add($argument)
}
$arguments.Add('/I"' + (Join-Path $sourceRoot 'src') + '"')
$arguments.Add('/Fo"' + $buildRoot + '/"')
$arguments.Add('/Fe"' + $executable + '"')
foreach ($relative in $sources) {
    $source = Join-Path $sourceRoot $relative
    if (-not (Test-Path -LiteralPath $source)) { throw "Ninja source is missing: $relative" }
    $arguments.Add('"' + $source + '"')
}
$response = Join-Path $buildRoot 'ninja.rsp'
[IO.File]::WriteAllLines($response, $arguments, [Text.UTF8Encoding]::new($false))
Invoke-Checked $CompilerExecutable @('@' + $response)

# The Intel compiler's math runtime is needed even outside its developer shell.
$runtime = Join-Path (Split-Path -Parent $CompilerExecutable) 'libmmd.dll'
if (-not (Test-Path -LiteralPath $runtime)) { throw 'Intel math runtime libmmd.dll was not found beside the compiler' }
Copy-Item -LiteralPath $runtime -Destination (Join-Path $buildRoot 'libmmd.dll') -Force
Invoke-Checked $executable @('--version')
