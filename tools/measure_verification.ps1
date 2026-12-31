param([Parameter(Mandatory)][ValidatePattern('^[a-zA-Z0-9_-]+$')][string]$Label)
$ErrorActionPreference = 'Stop'
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    $dir = "output/verification/$Label"
    New-Item -ItemType Directory $dir | Out-Null
    $python = if ($env:SLIME_PYTHON) { $env:SLIME_PYTHON } else { 'python.exe' }
    git -c safe.directory=$((Get-Location).Path.Replace('\','/')) rev-parse HEAD > "$dir/revision.txt"
    git -c safe.directory=$((Get-Location).Path.Replace('\','/')) status --short -- tests tools scripts project.godot >> "$dir/revision.txt"
    $failures = @()
    foreach ($name in 'Quick','Full','movement','build_menu','language') {
        $watch = [Diagnostics.Stopwatch]::StartNew()
        if ($name -eq 'Quick') { ./verify.ps1 -Quick *> "$dir/$name.log" }
        elseif ($name -eq 'Full') { ./verify.ps1 *> "$dir/$name.log" }
        else { & $python -B tools/verify_slime.py run $name --json > "$dir/$name.json" }
        if ($LASTEXITCODE) { $failures += $name }
        "$name $LASTEXITCODE $($watch.Elapsed.TotalSeconds)" | Tee-Object -Append "$dir/times.txt"
    }
    # Independent full-order groups keep later cases reachable after preflight failures.
    ./tools/with-temp.ps1 {
        param($scratch)
        & $python -B tools/doc_drift.py *> "$dir/docs.log"
        $bad = $LASTEXITCODE
        & $python -B tools/generate_entries.py --check *> "$dir/entries.log"
        $bad += $LASTEXITCODE
        & $python -B -m unittest discover -v -b -s tests -p 'test_*.py' *> "$dir/python.log"
        $bad += $LASTEXITCODE
        & $python -B tools/verification_inventory.py $dir
        if ($bad -or $LASTEXITCODE) { throw "Independent checks failed. Inspect $dir" }
    }
    if ($failures) { throw "Failed $failures. Inspect $dir" }
} finally {
    Pop-Location
}
