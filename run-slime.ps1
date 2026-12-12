[CmdletBinding(DefaultParameterSetName = 'Island')]
param(
    [Parameter(ParameterSetName = 'Playground')]
    [switch]$Playground,
    [Parameter(ParameterSetName = 'Pcg')]
    [switch]$Pcg,
    [Parameter(ParameterSetName = 'CrawlPlayground')]
    [switch]$CrawlPlayground,
    [Parameter(ParameterSetName = 'AlpineLake')]
    [switch]$AlpineLake,
    [Parameter(ParameterSetName = 'Phase1')]
    [switch]$Phase1,
    [Parameter(ParameterSetName = 'Phase2')]
    [switch]$Phase2,
    [Parameter(ParameterSetName = 'Phase3')]
    [switch]$Phase3
)

$godotExecutable = & (Join-Path $PSScriptRoot 'tools/godot-path.ps1')

$godotArguments = @('--path', ('"{0}"' -f $PSScriptRoot))
if ($Pcg) {
    $godotArguments += 'res://scenes/pcg_test.tscn'
} elseif ($Playground) {
    $godotArguments += 'res://scenes/play_test.tscn'
} elseif ($CrawlPlayground) {
    $godotArguments += @('--', '--crawl')
} elseif ($AlpineLake) {
    $godotArguments += @('--', '--alpine')
} elseif ($Phase1) {
    $godotArguments += @('--script', 'res://scripts/phase_one_main.gd')
} elseif ($Phase2) {
    $godotArguments += @('--script', 'res://scripts/phase_one_main.gd', '--', '--phase-two')
} elseif ($Phase3) {
    $godotArguments += @('--', '--phase-three')
}

Start-Process -FilePath $godotExecutable -ArgumentList $godotArguments `
    -WorkingDirectory $PSScriptRoot -WindowStyle Normal -PassThru
