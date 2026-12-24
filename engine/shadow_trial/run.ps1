param([string]$Label = 'sun-trial', [switch]$World, [switch]$Rays, [switch]$Edges, [switch]$HistoryCheck, [switch]$Motion)
if ($Motion) {
    if ($World -or $Rays -or $Edges -or $HistoryCheck) { throw 'Choose one comparison.' }
    if ($Label -eq 'sun-trial') { $Label = 'sun-motion' }
}
if ($HistoryCheck) {
    $Edges = $true
    if ($Label -eq 'sun-trial') { $Label = 'sun-history' }
}
if (($Rays -and $World) -or ($Edges -and ($Rays -or $World))) { throw 'Choose one comparison.' }
if ($Edges -and $Label -eq 'sun-trial') { $Label = 'sun-edges' }
if ($Rays -and $Label -eq 'sun-trial') { $Label = 'sun-rays' }
if ($World -and $Label -eq 'sun-trial') { $Label = 'sun-world' }
$ErrorActionPreference = 'Stop'
if ($Label -notmatch '^[a-z0-9-]+$') { throw 'Use a short ASCII label.' }
$repo = (Resolve-Path "$PSScriptRoot/../..").Path
$python = @($env:SLIME_PYTHON, "$repo/.venv/Scripts/python.exe",
    "$HOME/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe") |
    Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
if (!$python) { throw 'Set SLIME_PYTHON.' }
$dest = Join-Path $repo ("screenshots/review/" + (Get-Date -Format yyyyMMdd-HHmmss) + "-$Label")
$src = "$repo/engine/.build/godot-4.7.2-stable"
$oldGodot = $env:GODOT
$oldMode = $env:SLIME_SUN_TRIAL
try {
    & "$repo/tools/with-temp.ps1" {
        param($scratch)
        $tree = "$scratch/engine/.build/godot-4.7.2-stable"
        robocopy $src $tree /E /MT:12 /R:1 /W:1 /XJ /NFL /NDL /NJH /NJS /NP /XD GodotSharp /XF *.exe *.pdb *.x86_64.obj | Out-Null
        if ($LASTEXITCODE -ge 8) {throw 'Engine snapshot failed'}
        foreach ($part in 'native','modules') {
            Copy-Item -LiteralPath "$repo/engine/$part" -Destination "$scratch/engine/$part" -Recurse
        }
        $options = @()
        if ($World) { $options += '--world' }
        if ($Rays) { $options += '--rays' }
        if ($Edges) { $options += '--edges' }
        if ($HistoryCheck) { $options += '--history-check' }
        if ($Motion) { $options += '--motion' }
        & $python -B "$PSScriptRoot/build.py" $scratch @options
        if ($LASTEXITCODE) {throw 'Experimental build failed'}
        Copy-Item "$src/bin/GodotSharp" -Destination $scratch -Recurse
        $env:GODOT = "$scratch/godot.windows.editor.x86_64.player.mono.console.exe"
        $env:SLIME_SUN_TRIAL = '0'
        Copy-Item "$PSScriptRoot/capture.gd.in" "$scratch/test.gd"
        $versions = 4
        if ($Motion) {
            $env:SLIME_SUN_TRIAL = '2'
            $versions = 2
            Add-Content -LiteralPath "$scratch/test.gd" -Value ("`n`n" + (Get-Content -Raw "$PSScriptRoot/motion_capture.gd.in"))
        }
        if ($Edges) {
            Add-Content -LiteralPath "$scratch/test.gd" -Value ("`n`n" + (Get-Content -Raw "$PSScriptRoot/edge_geometry.gd.in"))
        }
        if ($Rays) {
            $versions = 3
            Add-Content -LiteralPath "$scratch/test.gd" -Value ("`n`n" + (Get-Content -Raw "$PSScriptRoot/ray_capture.gd.in"))
        }
        Write-Output $dest
        foreach ($v in 1..$versions) {New-Item -ItemType Directory -Path "$dest/v$v" | Out-Null}
        uv run --no-project --with pywin32 --python 3.12 python -B "$repo/tools/capture.py" --fixed-fps 60 --quit-after 6200 --log-file "$scratch/run.log" --script "$scratch/test.gd" -- $dest $scratch @options
        if ($LASTEXITCODE) { throw "Capture failed" }
        $log = Get-Content -Raw "$scratch/run.log"
        if ($log -notmatch 'SUN_DONE' -or $log -match 'ERROR:') {throw 'Check render log'}
        if ($Motion) {
            foreach ($mode in 1..2) {
                if ($log -notmatch "SUN_MODE\s+$mode\s+taps\s+8\b") { throw 'Missing motion variant' }
            }
            $ffmpeg = uv run --no-project --with imageio-ffmpeg --python 3.12 python -B -c "import imageio_ffmpeg as ff; print(ff.get_ffmpeg_exe())"
            if ($LASTEXITCODE) {throw 'FFmpeg unavailable'}
            & $python -B "$PSScriptRoot/motion_analysis.py" $dest $scratch $ffmpeg
            if ($LASTEXITCODE) {throw 'Motion analysis failed'}
            return
        }
        if ($Edges) {
            Copy-Item -LiteralPath "$scratch/edge.bin.observed" -Destination "$dest/edge.bin"
        }
        if ($Rays) {
            Copy-Item -LiteralPath "$scratch/ray.bin.observed" -Destination "$dest/probe.bin"
            uv run --no-project --with imageio-ffmpeg --python 3.12 python -B "$PSScriptRoot/video.py" $dest $scratch --rays
            if ($LASTEXITCODE) {throw 'Video failed'}
            return
        }
        if ($World -and $log -notmatch 'SUN_MODE\s+-2\s+taps\s+8\b') { throw 'Missing world reference' }
        foreach ($v in 1..4) {
            $mode = $v - 1
            if ($mode -and $log -notmatch "SUN_MODE\s+$mode\s+taps\s+8\b") { throw 'Unexpected mode or samples' }
        }
        uv run --no-project --with imageio-ffmpeg --python 3.12 python -B "$PSScriptRoot/video.py" $dest $scratch
        if ($LASTEXITCODE) {throw 'Video failed'}
    }
} finally {
    $env:GODOT = $oldGodot
    $env:SLIME_SUN_TRIAL = $oldMode
}
