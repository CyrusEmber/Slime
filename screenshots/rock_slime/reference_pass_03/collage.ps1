$ErrorActionPreference = 'Stop'
$reviewRoot = $PSScriptRoot
$layout = Get-Content -LiteralPath (Join-Path $reviewRoot '../reference_pass_02/compare.ps1') -Raw
$definition = $layout.Substring(0, $layout.IndexOf('Write-ReviewSheet -Title'))
. ([scriptblock]::Create($definition.Replace('$PSScriptRoot', '$reviewRoot')))

Write-ReviewSheet -Title 'Rock Slime | Rounder Silhouette and Shallow Facets' `
    -Labels @('REFERENCE', 'BEFORE', 'AFTER') `
    -Stages @('reference', '../reference_pass_02/05_final', 'facets') `
    -Name 'reference_comparison.png' -Width 402
Write-ReviewSheet -Title 'Rock Slime | Shape Iteration' `
    -Labels @('BEFORE', 'ROUNDED', 'FACETED') `
    -Stages @('../reference_pass_02/05_final', 'rounded', 'facets') `
    -Name 'iteration_steps.png' -Width 402
Write-ReviewSheet -Title 'Rock Slime | Geometry in Grey Clay' `
    -Labels @('BEFORE', 'AFTER') -Stages @('clay_before', 'clay_after') `
    -Name 'geometry_comparison.png' -Width 402
