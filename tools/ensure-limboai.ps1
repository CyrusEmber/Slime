# Standalone Godot runs need editor discovery before parsing BTPlayer types.
$root = Split-Path -Parent $PSScriptRoot
$list = Join-Path $root '.godot/extension_list.cfg'
$extension = 'res://addons/limboai/bin/limboai.gdextension'
if ((Test-Path -LiteralPath $list) -and (Get-Content -LiteralPath $list) -contains $extension) {
    return
}
$console = & "$PSScriptRoot/godot-path.ps1" -Console
$import = Start-Process -FilePath $console -ArgumentList '--headless', '--path', ('"{0}"' -f $root), '--import' -NoNewWindow -Wait -PassThru
if ($import.ExitCode -or !(Test-Path -LiteralPath $list) -or
        (Get-Content -LiteralPath $list) -notcontains $extension) {
    throw 'Godot did not register LimboAI. Check the editor import log.'
}
