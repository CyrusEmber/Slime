param([string]$Blender = 'blender', [switch]$DetailTrial,
      [string]$Python = 'engine/.build/verify/Scripts/python.exe')

$ErrorActionPreference = 'Stop'
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    if ($Blender -eq 'blender' -and !(Get-Command blender -ErrorAction SilentlyContinue)) {
        $Blender = "${env:ProgramFiles(x86)}/Steam/steamapps/common/Blender/blender.exe"
    }
    ./tools/with-temp.ps1 { param($scratch)
        if ($DetailTrial) {
            # Review only. Leave the approved full resolution mesh in place.
            & $Blender -b --factory-startup --disable-autoexec production/models/hero1/assembly/latest/model.blend --python-exit-code 1 -P tools/bake_hero1_inlay.py -- --detail $scratch
            if ($LASTEXITCODE) { throw 'Shoulder detail bake failed.' }
            $engine = & ./tools/godot-path.ps1 -Console
            & $engine --headless --path "$PWD" --log-file "$scratch/reduce.log" --script res://tools/simplify_hero1_inlay.gd -- $scratch (Resolve-Path $Python).Path
            if ($LASTEXITCODE) { throw 'Shoulder simplification failed.' }
            $trial = New-Item -ItemType Directory "production/.local/hero1/shoulder_r/trials/$(Get-Date -Format yyyyMMdd-HHmmss)-detail"
            foreach ($name in 'p10.res', 'report.json') {
                Copy-Item -LiteralPath "$scratch/$name" -Destination $trial
            }
            $trial.FullName
            return
        }
        & $Blender -b --factory-startup --disable-autoexec production/models/hero1/assembly/latest/model.blend --python-exit-code 1 -P tools/bake_hero1_inlay.py -- $scratch
        if ($LASTEXITCODE) { throw 'Right shoulder bake failed.' }
        $engine = & ./tools/godot-path.ps1 -Console
        & $engine --headless --path "$PWD" --log-file "$scratch/pack.log" --script res://tools/pack_hero1_inlay.gd -- $scratch
        if ($LASTEXITCODE) { throw 'Right shoulder packaging failed.' }
    }
} finally {
    Pop-Location
}
