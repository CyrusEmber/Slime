param([switch]$Repeat)

$ErrorActionPreference = 'Stop'
$godot = & "$PSScriptRoot/godot-path.ps1" -Console
& "$PSScriptRoot/with-temp.ps1" {
    param($scratch)
    $oldAppData, $oldGodot = $env:APPDATA, $env:GODOT
    try {
        $env:GODOT = $godot
        # Both variants need the same isolated settings. Each instance uses 16 slots.
        $env:APPDATA = $scratch
        $cfg = Join-Path $scratch 'Godot/app_userdata/SlimeGame'
        New-Item -ItemType Directory -Force -Path $cfg | Out-Null
        Set-Content -LiteralPath "$cfg/slime_physics.cfg" -Value "[rendering]`nlimits/global_shader_variables/buffer_size=262144" -Encoding utf8
        $order = @('--districts', '--auto')
        if ($Repeat) { $order += @('--auto', '--districts') }
        foreach ($mode in $order) {
            $log = Join-Path $scratch 'measurements.txt'
            python "$PSScriptRoot/capture.py" --fixed-fps 60 --quit-after 1600 --script res://tools/profile_building_instances.gd -- $mode > $log 2>&1
            $code = $LASTEXITCODE
            $lines = Get-Content -LiteralPath $log
            $lines -match '^(MODE|COUNT|COLUMNS|DATA) '
            if ($code -or ($lines -match 'ERROR') -or ($lines -match '^DATA ').Count -ne 8) {
                $lines | Select-Object -Last 15
                throw "Building benchmark failed for $mode"
            }
        }
    } finally {
        $env:APPDATA, $env:GODOT = $oldAppData, $oldGodot
    }
}
