[CmdletBinding()]
param()

& "$PSScriptRoot/tools/ensure-limboai.ps1"
$godotExecutable = & (Join-Path $PSScriptRoot 'tools/godot-path.ps1')

$godotArguments = @('--path', ('"{0}"' -f $PSScriptRoot))

Start-Process -FilePath $godotExecutable -ArgumentList $godotArguments `
    -WorkingDirectory $PSScriptRoot -WindowStyle Normal -PassThru
