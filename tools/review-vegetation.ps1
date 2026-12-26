param(
    [Parameter(Mandatory)][ValidateSet('oak','pine','cypress')][string]$Species,
    [Parameter(Mandatory)][ValidatePattern('^[\w-]+$')][string]$Round,
    [Parameter(Mandatory)][ValidateRange(1,999)][int]$Version,
    [string]$Python = 'python'
)
$ErrorActionPreference = 'Stop'
if ($Python -eq 'python' -and (Get-Command python -ErrorAction SilentlyContinue).Source -like '*WindowsApps*') {
    $bundled = Join-Path $HOME '.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe'
    if (Test-Path -LiteralPath $bundled) { $Python = $bundled }
}
$repo = Split-Path -Parent $PSScriptRoot
$target = Join-Path $repo "screenshots/temporary/植被/$Round/v$Version"
if (Test-Path -LiteralPath $target) { throw "Capture already exists at $target" }
$ffmpeg = (Get-Command ffmpeg -ErrorAction SilentlyContinue).Source
if (!$ffmpeg) {
    $ffmpeg = & $Python -B -c "import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())"
    if ($LASTEXITCODE) { throw 'Install ffmpeg or imageio-ffmpeg' }
}
& "$PSScriptRoot/with-temp.ps1" { param($scratch)
    $shots = (New-Item -ItemType Directory -Path "$scratch/shots").FullName
    & $Python -B "$PSScriptRoot/capture.py" --resolution 3840x2160 --script res://tools/review_vegetation.gd -- $Species $shots $scratch
    if ($LASTEXITCODE) { throw 'Vegetation capture failed' }
    & $ffmpeg -loglevel error -framerate 24 -i "$scratch/%03d.png" -c:v libx264 -crf 16 -pix_fmt yuv420p -movflags +faststart "$shots/motion.mp4"
    if ($LASTEXITCODE -or (Get-ChildItem $scratch -Filter '*.png').Count -ne 96 -or (Get-ChildItem $shots -Filter '*.png').Count -ne 10) {
        throw 'Incomplete vegetation preview'
    }
    New-Item -ItemType Directory -Path $target | Out-Null
    Copy-Item -Path "$shots/*" -Destination $target
}
