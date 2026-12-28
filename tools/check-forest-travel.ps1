$ErrorActionPreference = 'Stop'
$oldGodot = $env:GODOT
$python = $env:SLIME_PYTHON
if (-not $python) {
    $python = @("$PSScriptRoot/../.venv/Scripts/python.exe",
        (Get-Command python.exe -ErrorAction SilentlyContinue).Source,
        "$HOME/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe") |
        Where-Object { $_ -and $_ -notlike '*\Microsoft\WindowsApps\*' -and (Test-Path -LiteralPath $_) } |
        Select-Object -First 1
}
if (-not $python) { throw 'Set SLIME_PYTHON to a Python executable with pywin32.' }
try {
    $env:GODOT = & "$PSScriptRoot/godot-path.ps1" -Console
    & "$PSScriptRoot/with-temp.ps1" {
        param($scratch)
        $log = Join-Path $scratch 'travel.log'
        $output = & $python -B "$PSScriptRoot/capture.py" --fixed-fps 60 --resolution 1280x720 `
            --log-file $log --script res://tools/check_forest_travel.gd
        $code = $LASTEXITCODE
        $output -match '^(STOP |FOREST |PASS_FOREST_TRAVEL=)'
        if ($code -or ($output -match 'ERROR:') -or !($output -match '^PASS_FOREST_TRAVEL=true')) {
            $output | Select-Object -First 16
            throw 'Forest travel failed'
        }
    }
} finally {
    $env:GODOT = $oldGodot
}
