[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)] [string] $SourceDirectory,
    [Parameter(Mandatory = $true)] [string] $BuildDirectory,
    [Parameter(Mandatory = $true)] [string] $InstallDirectory
)

$ErrorActionPreference = 'Stop'
function Get-NativePath([string] $Path) { [IO.Path]::GetFullPath($Path).Replace('\', '/') }
function Invoke-Checked([string] $FilePath, [string[]] $Arguments) {
    & $FilePath @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$FilePath failed with exit code $LASTEXITCODE" }
}
function Import-MSVCEnvironment {
    if ((Get-Command cl.exe -ErrorAction SilentlyContinue) -and (Get-Command nmake.exe -ErrorAction SilentlyContinue)) { return }
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswhere)) { throw 'Visual Studio Installer vswhere.exe was not found' }
    $installationPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($LASTEXITCODE -ne 0 -or -not $installationPath) { throw 'No Visual Studio installation with the MSVC x64 tools was found' }
    $developerCommand = Join-Path $installationPath 'Common7/Tools/VsDevCmd.bat'
    $developerArguments = 'call "{0}" -no_logo -arch=x64 -host_arch=x64 >nul && set' -f $developerCommand
    $environment = & $env:ComSpec /d /c $developerArguments
    if ($LASTEXITCODE -ne 0) { throw 'Visual Studio developer environment initialization failed' }
    foreach ($entry in $environment) {
        if ($entry -match '^([^=]+)=(.*)$') { Set-Item -Path "Env:$($Matches[1])" -Value $Matches[2] }
    }
}
function Read-BootstrapList([int] $Start, [string] $Name) {
    $items = [Collections.Generic.List[string]]::new()
    $terminated = $false
    for ($index = $Start + 1; $index -lt $script:bootstrapLines.Count; ++$index) {
        $line = $script:bootstrapLines[$index].Trim()
        $isLast = $line.EndsWith('"')
        $item = $line.TrimEnd('"').TrimEnd('\').Trim()
        if ($item) { $items.Add($item) }
        if ($isLast) {
            $terminated = $true
            break
        }
    }
    if (-not $terminated) { throw "The upstream $Name list is unterminated" }
    if ($items.Count -eq 0) { throw "The upstream $Name list is empty" }
    $items.ToArray()
}
function Get-BootstrapList([string] $Name) {
    $start = -1
    for ($index = 0; $index -lt $script:bootstrapLines.Count; ++$index) {
        if ($script:bootstrapLines[$index].TrimStart() -eq ($Name + '="\')) {
            $start = $index
            break
        }
    }
    if ($start -lt 0) { throw "Unable to find $Name in the upstream bootstrap script" }
    Read-BootstrapList $start $Name
}
function Get-BootstrapListContaining([string] $Name, [string] $RequiredItem) {
    $escapedName = [regex]::Escape($Name)
    $openingPattern = '^\s*' + $escapedName + '="(?:\$\{' + $escapedName + '\}\s*)?\\\s*$'
    $matchingList = $null
    $matchCount = 0
    for ($index = 0; $index -lt $script:bootstrapLines.Count; ++$index) {
        if ($script:bootstrapLines[$index] -notmatch $openingPattern) { continue }
        $items = @(Read-BootstrapList $index $Name)
        if ($items -notcontains $RequiredItem) { continue }
        $matchingList = $items
        ++$matchCount
    }
    if ($matchCount -ne 1) {
        throw "Expected one upstream $Name list containing $RequiredItem, found $matchCount"
    }
    $matchingList
}
function Write-Utf8File([string] $Path, [string[]] $Lines) {
    [IO.File]::WriteAllLines($Path, $Lines, [Text.UTF8Encoding]::new($false))
}
function Replace-Required(
    [string] $Content,
    [string] $OldValue,
    [string] $NewValue,
    [int] $ExpectedCount = 1,
    [string] $Description = 'CMake source'
) {
    $actualCount = [regex]::Matches($Content, [regex]::Escape($OldValue)).Count
    if ($actualCount -ne $ExpectedCount) {
        throw "Expected $ExpectedCount occurrences while adapting $Description, found $actualCount"
    }
    $Content.Replace($OldValue, $NewValue)
}
function Convert-KWSysTemplate([string] $InputPath, [string] $OutputPath) {
    $content = Get-Content -Raw -LiteralPath $InputPath
    $replacements = @{
        '@KWSYS_NAMESPACE@' = 'cmsys'; '@KWSYS_BUILD_SHARED@' = '0'; '@KWSYS_LFS_AVAILABLE@' = '0'
        '@KWSYS_LFS_REQUESTED@' = '0'; '@KWSYS_NAME_IS_KWSYS@' = '0'; '@KWSYS_STL_HAS_WSTRING@' = '1'
        '@KWSYS_CXX_HAS_EXT_STDIO_FILEBUF_H@' = '0'; '@KWSYS_SYSTEMTOOLS_USE_TRANSLATION_MAP@' = '1'
    }
    foreach ($replacement in $replacements.GetEnumerator()) { $content = $content.Replace($replacement.Key, $replacement.Value) }
    [IO.File]::WriteAllText($OutputPath, $content, [Text.UTF8Encoding]::new($false))
}
function Compile-Sources([string] $Name, [string[]] $Sources, [string[]] $AdditionalArguments) {
    $objectDirectory = Join-Path $script:bootstrapRoot "obj/$Name"
    New-Item -ItemType Directory -Force -Path $objectDirectory | Out-Null
    $response = [Collections.Generic.List[string]]::new()
    foreach ($argument in $script:commonCompileArguments + $AdditionalArguments) { $response.Add($argument) }
    $response.Add('/Fo' + (Get-NativePath $objectDirectory) + '/')
    foreach ($source in $Sources) { $response.Add('"' + (Get-NativePath $source) + '"') }
    $responsePath = Join-Path $script:bootstrapRoot "compile-$Name.rsp"
    Write-Utf8File $responsePath $response.ToArray()
    Invoke-Checked 'cl.exe' @('@' + $responsePath)
    foreach ($source in $Sources) { $script:objectFiles.Add((Join-Path $objectDirectory ([IO.Path]::GetFileNameWithoutExtension($source) + '.obj'))) }
}

$sourceRoot = [IO.Path]::GetFullPath($SourceDirectory)
$buildRoot = [IO.Path]::GetFullPath($BuildDirectory)
$installRoot = [IO.Path]::GetFullPath($InstallDirectory)
$bootstrapRoot = Join-Path $buildRoot 'BootstrapMSVC'
$cmsysRoot = Join-Path $bootstrapRoot 'cmsys'
if (-not (Test-Path -LiteralPath (Join-Path $sourceRoot 'Source/CMakeVersion.cmake'))) { throw "CMake source tree not found at $sourceRoot" }
$script:bootstrapLines = Get-Content -LiteralPath (Join-Path $sourceRoot 'bootstrap')
Import-MSVCEnvironment
New-Item -ItemType Directory -Force -Path $bootstrapRoot, $cmsysRoot, $installRoot | Out-Null
$versionFile = Get-Content -Raw -LiteralPath (Join-Path $sourceRoot 'Source/CMakeVersion.cmake')
$versionParts = @{}
foreach ($part in 'MAJOR', 'MINOR', 'PATCH') {
    if ($versionFile -notmatch "set\(CMake_VERSION_$part ([0-9]+)\)") { throw "Unable to read CMake $part version" }
    $versionParts[$part] = $Matches[1]
}
$cmakeVersion = "$($versionParts.MAJOR).$($versionParts.MINOR).$($versionParts.PATCH)"
$sourceNative = Get-NativePath $sourceRoot
$buildNative = Get-NativePath $buildRoot
$installNative = Get-NativePath $installRoot
Write-Utf8File (Join-Path $bootstrapRoot 'cmConfigure.h') @(
    '#pragma once'; "#define CMAKE_BOOTSTRAP_SOURCE_DIR `"$sourceNative`""; "#define CMAKE_BOOTSTRAP_BINARY_DIR `"$buildNative`""
    '#define CMake_DEFAULT_RECURSION_LIMIT 400'; '#define CMAKE_BIN_DIR "/bootstrap-not-installed"'
    '#define CMAKE_DATA_DIR "/bootstrap-not-installed"'; '#define CM_FALLTHROUGH'; '#define CMAKE_BOOTSTRAP_MAKEFILES'
    '#ifndef NOMINMAX'; '#  define NOMINMAX'; '#endif'; '#ifndef KWSYS_ENCODING_DEFAULT_CODEPAGE'
    '#  define KWSYS_ENCODING_DEFAULT_CODEPAGE CP_UTF8'; '#endif'
)
Write-Utf8File (Join-Path $bootstrapRoot 'cmVersionConfig.h') @(
    "#define CMake_VERSION_MAJOR $($versionParts.MAJOR)"; "#define CMake_VERSION_MINOR $($versionParts.MINOR)"
    "#define CMake_VERSION_PATCH $($versionParts.PATCH)"; "#define CMake_VERSION `"$cmakeVersion`""
)
Write-Utf8File (Join-Path $bootstrapRoot 'cmThirdParty.h') @('#pragma once')
Write-Utf8File (Join-Path $bootstrapRoot 'cmSTL.hxx') @()
Convert-KWSysTemplate (Join-Path $sourceRoot 'Source/kwsys/Configure.h.in') (Join-Path $cmsysRoot 'Configure.h')
Convert-KWSysTemplate (Join-Path $sourceRoot 'Source/kwsys/Configure.hxx.in') (Join-Path $cmsysRoot 'Configure.hxx')
foreach ($header in Get-BootstrapList 'KWSYS_FILES') {
    $content = (Get-Content -Raw -LiteralPath (Join-Path $sourceRoot "Source/kwsys/$header.in")).Replace('@KWSYS_NAMESPACE@', 'cmsys')
    [IO.File]::WriteAllText((Join-Path $cmsysRoot $header), $content, [Text.UTF8Encoding]::new($false))
}

$cmakeSource = (Get-Content -Raw -LiteralPath (Join-Path $sourceRoot 'Source/cmake.cxx')).Replace("`r`n", "`n")
$cmakeSource = Replace-Required $cmakeSource `
    "#if defined(__MINGW32__) && defined(CMAKE_BOOTSTRAP)`n#  define CMAKE_BOOT_MINGW`n#endif" `
    "#if defined(__MINGW32__) && defined(CMAKE_BOOTSTRAP)`n#  define CMAKE_BOOT_MINGW`n#endif`n`n#if defined(CMAKE_BOOTSTRAP_NMAKE)`n#  define CMAKE_BOOT_MINGW`n#  include `"cmGlobalNMakeMakefileGenerator.h`"`n#endif" `
    1 'the bootstrap generator includes'
$cmakeSource = Replace-Required $cmakeSource `
    "void cmake::AddDefaultGenerators()`n{" `
    "void cmake::AddDefaultGenerators()`n{`n#if defined(CMAKE_BOOTSTRAP_NMAKE)`n  this->Generators.push_back(cmGlobalNMakeMakefileGenerator::NewFactory());`n#endif" `
    1 'the default generator registration'
$bootstrapCMakeSource = Join-Path $bootstrapRoot 'cmake.cxx'
[IO.File]::WriteAllText($bootstrapCMakeSource, $cmakeSource, [Text.UTF8Encoding]::new($false))
$coreSources = [Collections.Generic.List[string]]::new()
foreach ($name in Get-BootstrapList 'CMAKE_CXX_SOURCES') { $coreSources.Add((Join-Path $sourceRoot "Source/$name.cxx")) }
$coreSources[$coreSources.IndexOf((Join-Path $sourceRoot 'Source/cmake.cxx'))] = $bootstrapCMakeSource
$nativeGeneratorSources = @(
    Get-BootstrapListContaining 'CMAKE_CXX_SOURCES' 'cmGlobalUnixMakefileGenerator3'
    Get-BootstrapListContaining 'CMAKE_CXX_SOURCES' 'cmGlobalMinGWMakefileGenerator'
    'cmGlobalNMakeMakefileGenerator'
)
$duplicateGeneratorSources = @($nativeGeneratorSources | Group-Object | Where-Object Count -gt 1)
if ($duplicateGeneratorSources.Count -ne 0) {
    throw "Upstream bootstrap generator lists overlap: $($duplicateGeneratorSources.Name -join ', ')"
}
foreach ($name in $nativeGeneratorSources) { $coreSources.Add((Join-Path $sourceRoot "Source/$name.cxx")) }
foreach ($name in Get-BootstrapList 'CMAKE_STD_CXX_SOURCES') { $coreSources.Add((Join-Path $sourceRoot "Utilities/std/cm/bits/$name.cxx")) }
foreach ($name in Get-BootstrapList 'LexerParser_CXX_SOURCES') { $coreSources.Add((Join-Path $sourceRoot "Source/LexerParser/$name.cxx")) }

$commonCompileArguments = @(
    '/nologo', '/c', '/MP', '/O2', '/EHsc', '/std:c++17', '/DNDEBUG', '/DCMAKE_BOOTSTRAP'
    '/DCMAKE_BOOTSTRAP_NMAKE', '/DHAVE_ENVIRON_NOT_REQUIRE_PROTOTYPE'
    '/DWIN32_LEAN_AND_MEAN', '/D_CRT_SECURE_NO_WARNINGS'
    '/I' + (Get-NativePath $bootstrapRoot), '/I' + (Get-NativePath (Join-Path $sourceRoot 'Source'))
    '/I' + (Get-NativePath (Join-Path $sourceRoot 'Source/LexerParser'))
    '/I' + (Get-NativePath (Join-Path $sourceRoot 'Source/kwsys'))
    '/I' + (Get-NativePath (Join-Path $sourceRoot 'Utilities/std'))
    '/I' + (Get-NativePath (Join-Path $sourceRoot 'Utilities'))
)
$objectFiles = [Collections.Generic.List[string]]::new()
Compile-Sources 'core' $coreSources.ToArray() @('/TP')
$coreCSources = foreach ($name in Get-BootstrapList 'CMAKE_C_SOURCES') { Join-Path $sourceRoot "Source/$name.c" }
Compile-Sources 'core-c' $coreCSources @('/TC')
$lexerCSources = foreach ($name in Get-BootstrapList 'LexerParser_C_SOURCES') { Join-Path $sourceRoot "Source/LexerParser/$name.c" }
Compile-Sources 'lexer-c' $lexerCSources @('/TC')
$kwsysCxxSources = foreach ($name in Get-BootstrapList 'KWSYS_CXX_SOURCES') {
    if ($name -eq 'SystemTools') {
        $systemTools = Get-Content -Raw -LiteralPath (Join-Path $sourceRoot 'Source/kwsys/SystemTools.cxx')
        $legacyBufferCount = [regex]::Matches($systemTools, [regex]::Escape('byte buffer[')).Count
        $nativeBufferCount = [regex]::Matches($systemTools, [regex]::Escape('BYTE buffer[')).Count
        if ($legacyBufferCount -eq 3) {
            $systemTools = $systemTools.Replace('byte buffer[', 'BYTE buffer[')
        } elseif ($legacyBufferCount -ne 0 -or $nativeBufferCount -ne 3) {
            throw "Expected either 3 legacy or 3 native Windows buffers in kwsys SystemTools, found $legacyBufferCount and $nativeBufferCount"
        }
        $systemToolsPath = Join-Path $bootstrapRoot 'SystemTools.cxx'
        [IO.File]::WriteAllText($systemToolsPath, $systemTools, [Text.UTF8Encoding]::new($false))
        $systemToolsPath
    } else {
        Join-Path $sourceRoot "Source/kwsys/$name.cxx"
    }
}
Compile-Sources 'kwsys-cxx' $kwsysCxxSources @(
    '/TP', '/DKWSYS_NAMESPACE=cmsys', '/DKWSYS_CXX_HAS_SETENV=0', '/DKWSYS_CXX_HAS_UNSETENV=0'
    '/DKWSYS_CXX_HAS_ENVIRON_IN_STDLIB_H=0', '/DKWSYS_CXX_HAS_UTIMENSAT=0', '/DKWSYS_CXX_HAS_UTIMES=0'
    '/DKWSYS_ENCODING_DEFAULT_CODEPAGE=CP_ACP'
)
$kwsysCSources = foreach ($name in Get-BootstrapList 'KWSYS_C_SOURCES') { Join-Path $sourceRoot "Source/kwsys/$name.c" }
Compile-Sources 'kwsys-c' $kwsysCSources @('/TC', '/DKWSYS_NAMESPACE=cmsys', '/DKWSYS_ENCODING_DEFAULT_CODEPAGE=CP_ACP', '/DKWSYS_STRING_C')
$libuvSources = Get-BootstrapListContaining 'LIBUV_C_SOURCES' 'src/win/core.c' |
    ForEach-Object { Join-Path $sourceRoot "Utilities/cmlibuv/$_" }
Compile-Sources 'libuv' $libuvSources @(
    '/TC', '/DWIN32_LEAN_AND_MEAN', '/D_WIN32_WINNT=0x0600'
    '/I' + (Get-NativePath (Join-Path $sourceRoot 'Utilities/cmlibuv/include'))
    '/I' + (Get-NativePath (Join-Path $sourceRoot 'Utilities/cmlibuv/src'))
    '/I' + (Get-NativePath (Join-Path $sourceRoot 'Utilities/cmlibuv/src/win'))
)
$rhashSources = foreach ($name in Get-BootstrapList 'LIBRHASH_C_SOURCES') { Join-Path $sourceRoot "Utilities/cmlibrhash/$name" }
Compile-Sources 'rhash' $rhashSources @('/TC', '/DNO_IMPORT_EXPORT')
$jsonSources = foreach ($name in Get-BootstrapList 'JSONCPP_CXX_SOURCES') { Join-Path $sourceRoot "Utilities/cmjsoncpp/$name" }
Compile-Sources 'json' $jsonSources @('/TP', ('/I' + (Get-NativePath (Join-Path $sourceRoot 'Utilities/cmjsoncpp/include'))))

$linkResponse = [Collections.Generic.List[string]]::new()
$linkResponse.Add('/nologo')
$linkResponse.Add('/out:' + (Get-NativePath (Join-Path $bootstrapRoot 'cmake.exe')))
foreach ($objectFile in $objectFiles) { $linkResponse.Add('"' + (Get-NativePath $objectFile) + '"') }
foreach ($library in 'ws2_32.lib', 'psapi.lib', 'iphlpapi.lib', 'shell32.lib', 'user32.lib', 'userenv.lib', 'ole32.lib', 'oleaut32.lib', 'uuid.lib', 'advapi32.lib', 'dbghelp.lib') { $linkResponse.Add($library) }
$linkResponsePath = Join-Path $bootstrapRoot 'link.rsp'
Write-Utf8File $linkResponsePath $linkResponse.ToArray()
Invoke-Checked 'link.exe' @('@' + $linkResponsePath)

Write-Utf8File (Join-Path $bootstrapRoot 'InitialCacheFlags.cmake') @(
    'set(CMAKE_BUILD_TYPE "Release" CACHE STRING "Build type" FORCE)'
    "set(CMAKE_INSTALL_PREFIX `"$installNative`" CACHE PATH `"Install prefix`" FORCE)"
    'set(BUILD_CursesDialog OFF CACHE BOOL "Do not build ccmake" FORCE)'
    'set(BUILD_QtDialog OFF CACHE BOOL "Do not build cmake-gui" FORCE)'
    'set(BUILD_TESTING OFF CACHE BOOL "Do not build tests" FORCE)'
    'set(CMake_BUILD_LTO OFF CACHE BOOL "Do not use LTO" FORCE)'
)
$bootstrapCMake = Join-Path $bootstrapRoot 'cmake.exe'
Invoke-Checked $bootstrapCMake @(
    '-S', $sourceRoot, '-B', $buildRoot, '-C', (Join-Path $bootstrapRoot 'InitialCacheFlags.cmake')
    '-G', 'NMake Makefiles', '-DCMAKE_BOOTSTRAP=1', '-DCMAKE_USE_SYSTEM_LIBRARIES=0'
)
Push-Location $buildRoot
try {
    Invoke-Checked 'nmake.exe' @('/NOLOGO', 'cmake', 'ctest', 'cpack', 'cmcldeps')
} finally {
    Pop-Location
}
$runtimeData = Join-Path $installRoot "share/cmake-$($versionParts.MAJOR).$($versionParts.MINOR)"
New-Item -ItemType Directory -Force -Path (Join-Path $installRoot 'bin'), $runtimeData | Out-Null
foreach ($tool in 'cmake', 'ctest', 'cpack') {
    $builtTool = Join-Path $buildRoot "bin/$tool.exe"
    if (-not (Test-Path -LiteralPath $builtTool)) { throw "$tool was not produced at $builtTool" }
    Copy-Item -LiteralPath $builtTool -Destination (Join-Path $installRoot "bin/$tool.exe") -Force
}
$cmcldepsExecutable = Join-Path $buildRoot 'bin/cmcldeps.exe'
if (-not (Test-Path -LiteralPath $cmcldepsExecutable)) {
    throw "cmcldeps was not produced at $cmcldepsExecutable"
}
Copy-Item -LiteralPath $cmcldepsExecutable -Destination (Join-Path $installRoot 'bin/cmcldeps.exe') -Force
New-Item -ItemType Directory -Force -Path (Join-Path $runtimeData 'Modules'), (Join-Path $runtimeData 'Templates') | Out-Null
Copy-Item -Path (Join-Path $sourceRoot 'Modules/*') -Destination (Join-Path $runtimeData 'Modules') -Recurse -Force
Copy-Item -Path (Join-Path $sourceRoot 'Templates/*') -Destination (Join-Path $runtimeData 'Templates') -Recurse -Force
Invoke-Checked (Join-Path $installRoot 'bin/cmake.exe') @('--version')
