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
        $flags = @()
        if ($Gallery) { $flags += '--capture' }
        $log = Join-Path $scratch 'measurements.txt'
        python "$PSScriptRoot/capture.py" --fixed-fps 60 --quit-after 7000 --script res://tools/profile_sun_shadows.gd -- @flags > $log 2>&1
        $code = $LASTEXITCODE
        $lines = Get-Content -LiteralPath $log
        $lines -match '^(INFO|COLUMNS|DATA) '
        if ($code -or ($lines -match 'ERROR') -or ($lines -match '^DATA ').Count -ne 72) {
            $lines | Select-Object -First 20
            $lines | Select-Object -Last 12
            throw 'Shadow benchmark failed'
        }
        if ($Gallery) {
            $names = 'base','off','24m','18m','12m','four','one','small','combo'
            foreach ($index in 1..9) {
                $d = Join-Path $Gallery "v$index-$($names[$index - 1])"
                New-Item -ItemType Directory -Path $d -Force | Out-Null
                foreach ($shot in '000','008','015','016','023','024') {
                    Copy-Item "$scratch/v$index-$shot.png" -Destination "$d/$shot.png"
                }
                & $ff -y -loglevel error -framerate 16 -i "$scratch/v$index-%03d.png" -pix_fmt yuv420p -c:v libx264 -movflags +faststart "$d/motion.mp4"
                if ($LASTEXITCODE) { throw 'Encoding failed' }
            }
        }
    } finally {
        $env:APPDATA, $env:GODOT = $oldAppData, $oldGodot
    }
}
