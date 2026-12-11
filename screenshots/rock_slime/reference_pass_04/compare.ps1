$ErrorActionPreference = 'Stop'
$reviewRoot = $PSScriptRoot
$layout = Get-Content -LiteralPath (Join-Path $reviewRoot '../reference_pass_02/compare.ps1') -Raw
$definition = $layout.Substring(0, $layout.IndexOf('Write-ReviewSheet -Title'))
. ([scriptblock]::Create($definition.Replace('$PSScriptRoot', '$reviewRoot')))

Write-ReviewSheet -Title 'Rock Slime | Local Facet Contrast' `
    -Labels @('REFERENCE', 'BEFORE', 'AFTER') `
    -Stages @('reference', '../reference_pass_03/facets', 'after') `
    -Name 'reference_comparison.png' -Width 402

$sheet = [System.Drawing.Bitmap]::new(1048, 1129)
$canvas = [System.Drawing.Graphics]::FromImage($sheet)
$canvas.Clear([System.Drawing.Color]::FromArgb(30, 27, 25))
$canvas.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$canvas.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
$heading = [System.Drawing.Font]::new('Segoe UI', 22, [System.Drawing.FontStyle]::Bold)
$label = [System.Drawing.Font]::new('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
$ink = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(242, 233, 220))
$reference = [System.Drawing.Bitmap]::new('D:\Slime\ref\PureStoneSlime.png')
$referenceCrops = @(
    [System.Drawing.Rectangle]::new(1130, 103, 122, 90),
    [System.Drawing.Rectangle]::new(1346, 107, 120, 89)
)
$renderCrops = @(
    [System.Drawing.Rectangle]::new(266, 205, 402, 297),
    [System.Drawing.Rectangle]::new(208, 218, 394, 291)
)
try {
    $canvas.DrawString('Facet Detail | Side Shoulder and Rear Belly', $heading, $ink, 17, 12)
    $views = @('side', 'back')
    $titles = @('SIDE SHOULDER', 'REAR BELLY')
    $rows = @('REFERENCE', 'BEFORE', 'AFTER')
    for ($col = 0; $col -lt 2; $col++) {
        $x = 116 + 464 * $col
        $canvas.DrawString($titles[$col], $label, $ink, $x, 65)
        for ($row = 0; $row -lt 3; $row++) {
            $y = 91 + 344 * $row
            if ($col -eq 0) {
                $canvas.DrawString($rows[$row], $label, $ink, 15, ($y + 12))
            }
            $dest = [System.Drawing.Rectangle]::new($x, $y, 456, 337)
            if ($row -eq 0) {
                $canvas.DrawImage($reference, $dest, $referenceCrops[$col], [System.Drawing.GraphicsUnit]::Pixel)
                continue
            }
            $stage = @('../reference_pass_03/facets', 'after')[$row - 1]
            $frame = [System.Drawing.Bitmap]::new((Join-Path $reviewRoot "$stage/$($views[$col]).png"))
            try {
                $canvas.DrawImage($frame, $dest, $renderCrops[$col], [System.Drawing.GraphicsUnit]::Pixel)
            } finally {
                $frame.Dispose()
            }
        }
    }
    $sheet.Save((Join-Path $reviewRoot 'facet_details.png'), [System.Drawing.Imaging.ImageFormat]::Png)
} finally {
    foreach ($item in @($sheet, $canvas, $heading, $label, $ink, $reference)) {
        $item.Dispose()
    }
}
