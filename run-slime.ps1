param(
    [switch]$Playground
)

$godotExecutable = 'D:\Godot\Godot_v4.7.2-stable_mono_win64.exe'
if (-not (Test-Path -LiteralPath $godotExecutable -PathType Leaf)) {
    throw "Slime's default Godot executable was not found at $godotExecutable."
}

$godotArguments = @('--path', ('"{0}"' -f $PSScriptRoot))
if ($Playground) {
    $godotArguments += 'res://scenes/playground.tscn'
}

Start-Process -FilePath $godotExecutable -ArgumentList $godotArguments `
    -WorkingDirectory $PSScriptRoot -WindowStyle Normal -PassThru
