[CmdletBinding()]
param()

& "$PSScriptRoot/tools/ensure-limboai.ps1"
$godotExecutable = & (Join-Path $PSScriptRoot 'tools/godot-path.ps1')
Start-Process -FilePath $godotExecutable -ArgumentList @('--path', ('"{0}"' -f $PSScriptRoot)) `
    -WorkingDirectory $PSScriptRoot -WindowStyle Normal -PassThru
