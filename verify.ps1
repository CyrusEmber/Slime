[CmdletBinding()]
param(
    [Parameter(Position = 0, ValueFromRemainingArguments)]
    [string[]]$Tests,
    [switch]$Quick,
    [string[]]$Spec
)

$ErrorActionPreference = 'Stop'
if ($Quick -and $Tests) { throw 'Use -Quick or named gameplay tests separately.' }
$python = $env:SLIME_PYTHON
if (-not $python) {
    $python = @("$PSScriptRoot\.venv\Scripts\python.exe",
        (Get-Command python.exe -ErrorAction SilentlyContinue).Source,
        "$HOME\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe") |
        Where-Object { $_ -and $_ -notlike '*\Microsoft\WindowsApps\*' -and (Test-Path -LiteralPath $_) } |
        Select-Object -First 1
}
if (-not $python) { throw 'Set SLIME_PYTHON to a Python 3.11+ executable.' }
$previous = $env:GODOT
Push-Location -LiteralPath $PSScriptRoot
try {
    if (-not $Tests) {
        & $python -B -c 'import sys, numpy, PIL; sys.exit(0 if sys.version_info >= (3,11) else 1)'
        if ($LASTEXITCODE) { throw "Use Python 3.11+ with NumPy and Pillow. Check SLIME_PYTHON." }
    }
    foreach ($name in $Spec) {
        if (Get-Command openspec -ErrorAction SilentlyContinue) {
            & openspec validate $name --strict
        } elseif (Get-Command npx.cmd -ErrorAction SilentlyContinue) {
            & npx.cmd --offline --yes --package=@fission-ai/openspec@2.4.0 openspec validate $name --strict
        } else {
            throw 'OpenSpec CLI required for -Spec. Install @fission-ai/openspec or add it to PATH.'
        }
        if ($LASTEXITCODE) { exit $LASTEXITCODE }
    }
    if ($Quick) { $Tests = @('--quick') }
    else {
        $env:GODOT = & ./tools/godot-path.ps1 -Console
        & ./tools/ensure-limboai.ps1
    }
    & $python -B -u tests/run.py @Tests
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
} finally {
    $env:GODOT = $previous
    Pop-Location
}
