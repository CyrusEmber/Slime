$ErrorActionPreference = 'Stop'
$godot = & "$PSScriptRoot/godot-path.ps1" -Console
& "$PSScriptRoot/with-temp.ps1" {
    param($scratch)
    $oldAppData, $oldGodot = $env:APPDATA, $env:GODOT
    try {
        $env:GODOT = $godot
        $env:APPDATA = $scratch
        $log = Join-Path $scratch 'casters.txt'
        python "$PSScriptRoot/capture.py" --fixed-fps 60 --quit-after 15500 --script res://tools/profile_shadow_casters.gd > $log 2>&1
        $code = $LASTEXITCODE
        $lines = Get-Content -LiteralPath $log
        $lines -match '^(INFO|TREE|COLUMNS|PART|CHECK|DATA) '
        if ($code -or ($lines -match 'ERROR') -or ($lines -match '^CHECK ').Count -ne 4 -or ($lines -match '^DATA .* all ').Count -ne 20) {
            $lines -match 'ERROR| at: '
            throw 'Caster benchmark failed'
        }
    } finally {
        $env:APPDATA, $env:GODOT = $oldAppData, $oldGodot
    }
}
