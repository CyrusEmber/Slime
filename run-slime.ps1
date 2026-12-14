[CmdletBinding()]
param([switch]$LegacyWater, [switch]$CrestWater, [switch]$CrestScene,
    [ValidateSet('Island','Wakes','Storm','Boats','Boat','Main','Stylized','Ripples','Waterfall','Examples')]
    [string]$CrestSample = 'Island')

if ($CrestSample -eq 'Examples') { $CrestScene = $true }
if ($CrestScene -and $CrestSample -eq 'Island') { throw 'Choose a package scene with -CrestSample.' }
if ($LegacyWater -and $CrestSample -ne 'Island') { throw 'Sample renderers require Crest.' }

if ($LegacyWater -and $CrestWater) { throw 'Select one water renderer.' }
if (!$LegacyWater) { $CrestWater = $true }
if ($CrestWater) {
    $island = $CrestSample -eq 'Island'
    $folder = if ($island) { 'data/island_water' } else { 'screenshots/islet/crest510' }
    foreach ($file in 'settings.json', 'foam.png', 'normals.png', 'caustics.png') {
        if (!(Test-Path -LiteralPath "$PSScriptRoot/$folder/$file" -PathType Leaf)) {
            if ($island) { throw "Missing game resource $folder/$file" }
            throw "Missing $file. Import the local Crest 5.10.0 package with tools/import_crest_data.py first."
        }
    }
}

& "$PSScriptRoot/tools/ensure-limboai.ps1"
$godotExecutable = & (Join-Path $PSScriptRoot 'tools/godot-path.ps1')

$godotArguments = @('--path', ('"{0}"' -f $PSScriptRoot))

if ($CrestScene) { $godotArguments += @('--script', 'res://scripts/gen/crest_scene.gd') }
if ($CrestWater) {
    New-Item -ItemType Directory -Force -Path "$PSScriptRoot/screenshots/islet/crest510" | Out-Null
    $previewLog = Join-Path $PSScriptRoot "screenshots/islet/crest510/preview-$PID.log"
    $godotArguments += @('--log-file', ('"{0}"' -f $previewLog), '--', '--crest-water', "--crest-sample=$CrestSample")
}
if ($CrestScene) { $godotArguments += '--crest-scene' }
if ($LegacyWater) { $godotArguments += @('--', '--legacy-water') }

Start-Process -FilePath $godotExecutable -ArgumentList $godotArguments `
    -WorkingDirectory $PSScriptRoot -WindowStyle Normal -PassThru
