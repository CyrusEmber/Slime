param([string]$Trial = "$(Get-Date -Format yyyyMMdd-HHmmss)-vespers", [string]$Python = 'engine/.build/verify/Scripts/python.exe', [switch]$Tiers)
$ErrorActionPreference = 'Stop'
if ($Trial -notmatch '^[a-zA-Z0-9_-]+$') {throw 'Use a new trial name.'}
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    ./tools/with-temp.ps1 {param($scratch)
        $folder = "$PWD/production/.local/hero1/vespers/trials/$Trial"
        $options = @()
        if ($Tiers) { $options += '--tiers' }
        & $Python -B tools/bake_vespers.py $folder $scratch @options
        if ($LASTEXITCODE) {throw 'Blade bake failed.'}
        $engine = & ./tools/godot-path.ps1 -Console
        $first = if ($Tiers) { "$folder/20000" } else { $folder }
        & $engine --headless --path "$PWD" --log-file "$scratch/pack.log" --script res://tools/pack_vespers.gd -- $first $scratch
        if ($LASTEXITCODE) {throw 'Blade packing failed.'}
        if ($Tiers) {Copy-Item -LiteralPath "$first/finish.res" -Destination "$folder/10000"}
        $folder
    }
} finally {
    Pop-Location
}
