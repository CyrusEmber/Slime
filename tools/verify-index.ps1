# Run the project Quick checks in an isolated checkout of the exact index.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
function Invoke-IndexGit {
    & git -c "safe.directory=$($repo.Replace('\','/'))" -C $repo @args
    if ($LASTEXITCODE) { throw 'Git index verification failed' }
}
& "$PSScriptRoot/with-temp.ps1" {
    param($scratch)
    $tree = Invoke-IndexGit write-tree
    $clean = Join-Path $scratch 'clean'
    Invoke-IndexGit clone --quiet --shared --no-checkout $repo $clean
    Invoke-IndexGit -C $clean read-tree --reset -u $tree
    $previous = $env:SLIME_ENGINE_BUILD
    try {
        if (!$previous) { $env:SLIME_ENGINE_BUILD = Join-Path $repo 'engine/.build' }
        & "$clean/verify.ps1" -Quick
        if ($LASTEXITCODE) { throw 'Staged checkout failed Quick checks' }
        if ($tree -ne (Invoke-IndexGit write-tree)) { throw 'Index changed during verification' }
        Write-Output "Verified index $tree"
    } finally {
        $env:SLIME_ENGINE_BUILD = $previous
    }
}
