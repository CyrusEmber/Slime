# Compare host submission cost without including frame capture in the timer.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$previous = $env:GODOT
Push-Location $root
try {
    $env:GODOT = (Resolve-Path 'engine/.build/godot-4.7.2-stable/bin/godot.windows.editor.x86_64.mono.console.exe').Path
    ./tools/with-temp.ps1 {
        param($scratch)
        foreach ($case in 'skin cpu_skin', 'skin', 'tet') {
            $script = 'res://engine/probe.gd'
            $options = $case.Split(' ')
            if ($case -eq 'tet') {
                $script = 'res://engine/tet_probe.gd'
                $options = @('gpu', 'verify_draw')
            } elseif ($case -eq 'skin') {
                $options += 'verify_draw'
            }
            $out = Join-Path $scratch 'out'
            python -B tools/capture.py --rendering-driver vulkan --resolution 960x540 --fixed-fps 60 --quit-after 180 --log-file "$scratch/g.log" --script $script -- @options *> $out
            $exitCode = $LASTEXITCODE
            $log = Get-Content -LiteralPath $out -Raw
            Write-Output "$case`n$log"
            $success = if ($case -eq 'tet') { 'TOPOLOGY valid true' } else { 'RESULT true' }
            if ($exitCode -or $log -match 'ERROR:|FAIL' -or $log -notmatch 'Forward\+' -or $log -notmatch $success) {
                throw "Forward+ check failed for $case"
            }
            if ($case -eq 'skin' -and [regex]::Matches($log, 'GPU skin bytes per update 288').Count -ne 2) {
                throw 'Missing GPU surface upload'
            }
        }
    }
} finally {
    Pop-Location
    $env:GODOT = $previous
}
