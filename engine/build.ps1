# Run from the project root. All vendor sources and artifacts are disposable.
param([int]$Jobs = 12)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$cache = Join-Path $PSScriptRoot '.build'
$src = Join-Path $cache 'godot-4.7.2-stable'
$modules = Join-Path $PSScriptRoot 'modules'
$stock = Split-Path -Parent (& "$repo/tools/godot-path.ps1" -Console)
& "$repo/tools/with-temp.ps1" {
    param($scratch)
    New-Item -ItemType Directory -Force $cache | Out-Null
    if (!(Test-Path "$src/SConstruct")) {
        $archive = Join-Path $scratch 'godot.tgz'
        curl.exe -fsSL --retry 2 'https://codeload.github.com/godotengine/godot/tar.gz/refs/tags/4.7.2-stable' -o $archive
        if ($LASTEXITCODE -or (Get-FileHash $archive).Hash -ne 'E954996374CBD1CB5D72E0E3781CC537408E6CE73B010B12C6C2F308A820690A') {
            throw 'Godot archive download or checksum failed'
        }
        tar -xf $archive -C $cache
        if ($LASTEXITCODE) { throw 'Archive extraction failed' }
    }
    if (!(Test-Path "$cache/scons410/SCons")) {
        python -m pip install --target "$cache/scons410" SCons==4.10.1
        if ($LASTEXITCODE) { throw 'SCons install failed' }
    }
    python -B "$PSScriptRoot/patch.py"
    if ($LASTEXITCODE) { throw 'Patch failed' }
    $previous = $env:PYTHONPATH
    Push-Location $src
    try {
        $env:PYTHONPATH = "$cache/scons410"
        python -m SCons platform=windows target=editor module_mono_enabled=yes "custom_modules=$modules" d3d12=no optimize=none debug_symbols=no dev_build=no disable_3d=no "-j$Jobs"
        if ($LASTEXITCODE) { throw 'Engine build failed' }
        if (!(Test-Path 'bin/GodotSharp')) {
            Copy-Item -LiteralPath "$stock/GodotSharp" -Destination 'bin/' -Recurse
        }
    } finally {
        Pop-Location
        $env:PYTHONPATH = $previous
    }
}
