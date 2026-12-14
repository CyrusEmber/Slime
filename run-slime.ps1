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
    foreach ($file in 'settings.json', 'foam.png', 'normals.png', 'caustics.png') {
        if (!(Test-Path -LiteralPath "$PSScriptRoot/screenshots/islet/crest510/$file" -PathType Leaf)) {
            throw "Missing $file. Import the local Crest 5.10.0 package with tools/import_crest_data.py first."
        }
    }
}

& "$PSScriptRoot/tools/ensure-limboai.ps1"
$godotExecutable = & (Join-Path $PSScriptRoot 'tools/godot-path.ps1')

$godotArguments = @('--path', ('"{0}"' -f $PSScriptRoot))

if ($CrestScene) { $godotArguments += @('--script', 'res://scripts/gen/crest_scene.gd') }
if ($CrestWater) {
    $previewLog = Join-Path $PSScriptRoot "screenshots/islet/crest510/preview-$PID.log"
    $godotArguments += @('--log-file', ('"{0}"' -f $previewLog), '--', '--crest-water', "--crest-sample=$CrestSample")
}
if ($CrestScene) { $godotArguments += '--crest-scene' }
if ($LegacyWater) { $godotArguments += @('--', '--legacy-water') }

Start-Process -FilePath $godotExecutable -ArgumentList $godotArguments `
    -WorkingDirectory $PSScriptRoot -WindowStyle Normal -PassThru
