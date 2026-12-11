[CmdletBinding(DefaultParameterSetName = 'Island')]
param(
    [Parameter(ParameterSetName = 'Playground')]
    [switch]$Playground,
    [Parameter(ParameterSetName = 'CrawlPlayground')]
    [switch]$CrawlPlayground,
    [Parameter(ParameterSetName = 'AlpineLake')]
    [switch]$AlpineLake,
    [Parameter(ParameterSetName = 'Phase1')]
    [switch]$Phase1,
    [Parameter(ParameterSetName = 'Phase2')]
    [switch]$Phase2
)

$godotExecutable = 'D:\Godot\Godot_v4.7.2-stable_mono_win64.exe'
if (-not (Test-Path -LiteralPath $godotExecutable -PathType Leaf)) {
    $godotExecutable = 'E:\Godot\Godot_v4.7.2-stable_mono_win64.exe'
}
if (-not (Test-Path -LiteralPath $godotExecutable -PathType Leaf)) {
    throw "Slime's Godot executable was not found under D:\Godot or E:\Godot."
}

$godotArguments = @('--path', ('"{0}"' -f $PSScriptRoot))
if ($Playground) {
    $godotArguments += 'res://scenes/playground.tscn'
} elseif ($CrawlPlayground) {
    $godotArguments += 'res://scenes/crawl_playground.tscn'
} elseif ($AlpineLake) {
    $godotArguments += 'res://scenes/alpine_demo.tscn'
} elseif ($Phase1) {
    $godotArguments += @('--script', 'res://scripts/phase_one_main.gd')
} elseif ($Phase2) {
    $godotArguments += @('--script', 'res://scripts/phase_one_main.gd', '--', '--phase-two')
}

Start-Process -FilePath $godotExecutable -ArgumentList $godotArguments `
    -WorkingDirectory $PSScriptRoot -WindowStyle Normal -PassThru
