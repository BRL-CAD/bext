function Invoke-Checked([string] $FilePath, [string[]] $Arguments) {
    $command = Get-Command $FilePath -ErrorAction Stop
    $previousPreference = $ErrorActionPreference
    try {
        # Windows PowerShell turns native stderr warnings into error records.
        # The executable's exit status, rather than its output stream, decides success.
        $ErrorActionPreference = 'Continue'
        & $command.Source @Arguments
        $status = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousPreference
    }
    if ($status -ne 0) { throw "$FilePath failed with exit code $status" }
}
