param([Parameter(Mandatory=$true)][string] $LiteralPath)
$ErrorActionPreference = 'Stop'
$version = [System.Diagnostics.FileVersionInfo]::GetVersionInfo(
    [System.IO.Path]::GetFullPath($LiteralPath))
if (-not $version.FileVersion) {
    throw 'The runtime has no file version resource'
}
[Console]::Write(($version.FileMajorPart, $version.FileMinorPart,
    $version.FileBuildPart, $version.FilePrivatePart) -join '.')
