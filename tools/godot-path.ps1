param([switch]$Console)

$base = 'Godot_v4.7.2-stable_mono_win64'
$name = if ($Console) { "${base}_console.exe" } else { "$base.exe" }
foreach ($candidate in @($env:GODOT, $env:GODOT_PATH, "D:\Godot\$name", "E:\Godot\$name")) {
    if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
        $matching = Join-Path (Split-Path -Parent (Resolve-Path -LiteralPath $candidate).Path) $name
        if ((Split-Path -Leaf $candidate) -in @("$base.exe", "${base}_console.exe") -and
            (Test-Path -LiteralPath $matching -PathType Leaf)) { return $matching }
        return (Resolve-Path -LiteralPath $candidate).Path
    }
}
throw 'Godot 4.7.2 Mono not found. Set GODOT to the executable path.'
