param([string]$Gallery)

$ErrorActionPreference = 'Stop'
$godot = & "$PSScriptRoot/godot-path.ps1" -Console
if ($Gallery) {
    $ff = python -c "import imageio_ffmpeg;print(imageio_ffmpeg.get_ffmpeg_exe())"
    if ($LASTEXITCODE) { throw 'FFmpeg unavailable' }
}
& "$PSScriptRoot/with-temp.ps1" {
    param($scratch)
    $oldAppData, $oldGodot = $env:APPDATA, $env:GODOT
    try {
        $env:GODOT = $godot
        $env:APPDATA = $scratch
        # Fixed 16 m batches can exhaust the default per-instance uniform pool.
        $cfg = Join-Path $scratch 'Godot/app_userdata/SlimeGame'
        New-Item -ItemType Directory -Force -Path $cfg | Out-Null
        Set-Content -LiteralPath "$cfg/slime_physics.cfg" -Value "[rendering]`nlimits/global_shader_variables/buffer_size=262144" -Encoding utf8
        $flags = @()
        if ($Gallery) { $flags += '--capture' }
        $log = Join-Path $scratch 'measurements.txt'
        python "$PSScriptRoot/capture.py" --fixed-fps 60 --quit-after 11000 --script res://tools/profile_forest_cells.gd -- @flags > $log 2>&1
        $code = $LASTEXITCODE
        $lines = Get-Content -LiteralPath $log
        $lines -match '^(INFO|TREE|LEVEL|COLUMNS|DATA) '
        if ($code -or ($lines -match 'ERROR') -or ($lines -match '^DATA ').Count -ne 128) {
            $lines -match 'ERROR| at: ' | Select-Object -First 10
            $lines | Select-Object -First 12
            $lines | Select-Object -Last 12
            throw 'Forest benchmark failed'
        }
        if ($Gallery) {
            $names = 'base','fixed32','fixed16','adaptive'
            foreach ($index in 1..4) {
                $d = Join-Path $Gallery "v$index-$($names[$index - 1])"
                New-Item -ItemType Directory -Path $d -Force | Out-Null
                foreach ($shot in '000','010','020','030') {
                    & $ff -y -loglevel error -f rawvideo -pixel_format rgba -video_size 1920x1080 -i "$scratch/v$index-$shot.rgba" -frames:v 1 "$d/$shot.png"
                    if ($LASTEXITCODE) { throw 'PNG encoding failed' }
                }
                $inputList = (0..39 | ForEach-Object { "$scratch/v$index-{0:D3}.rgba" -f $_ }) -join '|'
                & $ff -y -loglevel error -f rawvideo -pixel_format rgba -video_size 1920x1080 -framerate 10 -i "concat:$inputList" -frames:v 40 -pix_fmt yuv420p -c:v libx264 -movflags +faststart "$d/motion.mp4"
                if ($LASTEXITCODE) { throw 'Encoding failed' }
            }
        }
    } finally {
        $env:APPDATA, $env:GODOT = $oldAppData, $oldGodot
    }
}
