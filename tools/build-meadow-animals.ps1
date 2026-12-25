param([string]$Blender = "blender")

$ErrorActionPreference = 'Stop'
if (-not (Get-Command $Blender -ErrorAction SilentlyContinue)) {
    $Blender = "${env:ProgramFiles(x86)}/Steam/steamapps/common/Blender/blender.exe"
}
$godot = & "$PSScriptRoot/godot-path.ps1" -Console
& "$PSScriptRoot/with-temp.ps1" {
    param($scratch)
    & $Blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P "$PSScriptRoot/../assets/models/make_meadow_animals.py" -- $scratch
    if ($LASTEXITCODE) { throw 'Blender animal build failed' }
    & $godot --headless --path "$PSScriptRoot/.." --script res://tools/bake_meadow_animals.gd -- "$scratch/animals.json"
    if ($LASTEXITCODE) { throw 'Animal bake failed' }
}
