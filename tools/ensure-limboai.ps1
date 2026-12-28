# Standalone runs need Godot to discover both native extensions and script classes.
$root = Split-Path -Parent $PSScriptRoot
$list = Join-Path $root '.godot/extension_list.cfg'
$extension = 'res://addons/limboai/bin/limboai.gdextension'
$classes = Join-Path $root '.godot/global_script_class_cache.cfg'
function Test-SlimeScriptDiscovery {
    return (Test-Path -LiteralPath $list) -and (Get-Content -LiteralPath $list) -contains $extension -and
        (Test-Path -LiteralPath $classes) -and
        (Select-String -LiteralPath $classes -SimpleMatch 'res://scripts/core/physics_layers.gd' -Quiet)
}
if (Test-SlimeScriptDiscovery) {
    return
}
$console = & "$PSScriptRoot/godot-path.ps1" -Console
$import = Start-Process -FilePath $console -ArgumentList '--headless', '--path', ('"{0}"' -f $root), '--import' -NoNewWindow -Wait -PassThru
if ($import.ExitCode -or !(Test-SlimeScriptDiscovery)) {
    throw 'Godot did not register LimboAI and PhysicsLayers. Check the editor import log.'
}
