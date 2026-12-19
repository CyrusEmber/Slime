param(
    [string]$Part,
    [string]$Blender = 'blender'
)

$ErrorActionPreference = 'Stop'
$python = $env:SLIME_PYTHON
if (-not $python) {
    $python = @("$PSScriptRoot\..\.venv\Scripts\python.exe",
        (Get-Command python.exe -ErrorAction SilentlyContinue).Source,
        "$HOME\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe") |
        Where-Object { $_ -and $_ -notlike '*\Microsoft\WindowsApps\*' -and (Test-Path -LiteralPath $_) } |
        Select-Object -First 1
}
if (-not $python) { throw 'Set SLIME_PYTHON to a Python 3.11+ executable.' }
$options = @('--blender', $Blender)
if ($Part) { $options += @('--part', $Part) }
$scriptPath = Join-Path $PSScriptRoot 'hero1_sync_wear.py'
& "$PSScriptRoot/with-temp.ps1" {
    param($scratch)
    & $python -B $scriptPath @options
    if ($LASTEXITCODE) { throw "Hero1 armor sync failed ($LASTEXITCODE)." }
}
