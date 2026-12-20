param([Parameter(Mandatory)][string]$SourceTier, [Parameter(Mandatory)][string]$Trial)
$ErrorActionPreference = 'Stop'
if ($Trial -notmatch '^[a-zA-Z0-9_-]+$') {throw 'Use a fresh trial name.'}
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    ./tools/with-temp.ps1 {param($scratch)
        $folder = "$PWD/production/.local/hero1/assembly/trials/$Trial/baked"
        & engine/.build/verify/Scripts/python.exe -B tools/bake_cuirass.py $SourceTier $folder $scratch
        if ($LASTEXITCODE) {throw 'Cuirass bake failed.'}
        $engine = & ./tools/godot-path.ps1 -Console
        & $engine --headless --path "$PWD" --log-file "$scratch/pack.log" --script res://tools/pack_cuirass.gd -- $folder $scratch
        if ($LASTEXITCODE) {throw 'Packing failed.'}
    }
} finally {
    Pop-Location
}
