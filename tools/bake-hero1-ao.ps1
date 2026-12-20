<#
.SYNOPSIS
    Bake Hero1 armor visibility into a separate review GLB after batching or LOD.
.DESCRIPTION
    Requires the project's built Windows editor, Visual Studio x64 tools and NumPy.
    Use the final rigid assembly, before the runtime UV split on Pauldron.R.
    COLOR_0 alpha is linear visibility, identified by asset.extras.hero1_ao
    (the source SHA-256). The default output does not replace the selected GLB.
.EXAMPLE
    ./tools/bake-hero1-ao.ps1
.EXAMPLE
    ./tools/bake-hero1-ao.ps1 -Source 'production/runtime/hero1/assembly-lod.glb' -Output 'production/runtime/hero1/assembly-lod-ao.glb'
#>
param(
    [string]$Source = 'production/runtime/hero1/assembly.glb',
    [string]$Output = 'production/runtime/hero1/assembly-ao.glb',
    [int]$Samples = 160,
    [string]$Python = 'engine/.build/verify/Scripts/python.exe'
)
$ErrorActionPreference = 'Stop'
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    ./tools/with-temp.ps1 { param($scratch)
        if (-not (Get-Command cl.exe -ErrorAction SilentlyContinue)) {
            $vs = & "${env:ProgramFiles(x86)}/Microsoft Visual Studio/Installer/vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
            Import-Module "$vs/Common7/Tools/Microsoft.VisualStudio.DevShell.dll"
            Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -DevCmdArguments '-arch=x64 -host_arch=x64' | Out-Null
        }
        $src = (Resolve-Path 'engine/.build/godot-4.7.2-stable').Path
        $library = "$src/bin/obj/modules/module_raycast.windows.editor.x86_64.player.lib"
        cl.exe /nologo /O2 /EHsc /openmp /MT /LD "/I$src/thirdparty/embree/include" "/Fo$scratch/" `
            tools/hero1_ao.cpp "$library" psapi.lib advapi32.lib /link "/OUT:$scratch/ao.dll" "/IMPLIB:$scratch/ao.lib"
        if ($LASTEXITCODE) { throw 'AO compilation failed. Build the project editor first.' }
        & $Python -B tools/hero1_ao.py $Source $Output "$scratch/ao.dll" --samples $Samples
        if ($LASTEXITCODE) { throw 'AO bake failed.' }
    }
} finally {
    Pop-Location
}
