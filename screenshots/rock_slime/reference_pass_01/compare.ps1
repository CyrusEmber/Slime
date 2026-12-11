$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing.Common

$root = $PSScriptRoot
$ref = [System.Drawing.Bitmap]::new('D:\Slime\ref\PureStoneSlime.png')
$views = @('front', 'side', 'back')
$columnLabels = @('FRONT', 'SIDE', 'BACK')
$rowLabels = @('REFERENCE', 'BEFORE', 'CANDIDATE')
$refCrops = @(
    [System.Drawing.Rectangle]::new(832, 58, 204, 157),
    [System.Drawing.Rectangle]::new(1070, 58, 204, 157),
    [System.Drawing.Rectangle]::new(1300, 58, 204, 157)
)
$renderCrop = [System.Drawing.Rectangle]::new(67, 58, 666, 513)
$tileWidth = 418
$tileHeight = 322
$gap = 8
$left = 132
$top = 104
$sheet = [System.Drawing.Bitmap]::new(1420, 1103)
$canvas = [System.Drawing.Graphics]::FromImage($sheet)
$canvas.Clear([System.Drawing.Color]::FromArgb(30, 27, 25))
$canvas.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$canvas.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
$label = [System.Drawing.Font]::new('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
$title = [System.Drawing.Font]::new('Segoe UI', 24, [System.Drawing.FontStyle]::Bold)
$ink = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(242, 233, 220))
$dim = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(193, 180, 162))
try {
    $canvas.DrawString('Rock Slime | Reference Review', $title, $ink, 22, 14)
    for ($col = 0; $col -lt 3; $col++) {
        $x = $left + $col * ($tileWidth + $gap)
        $canvas.DrawString($columnLabels[$col], $label, $dim, $x, 75)
        for ($row = 0; $row -lt 3; $row++) {
            $y = $top + $row * ($tileHeight + $gap)
            if ($col -eq 0) {
                $canvas.DrawString($rowLabels[$row], $label, $ink, 18, ($y + 15))
            }
            $dest = [System.Drawing.Rectangle]::new($x, $y, $tileWidth, $tileHeight)
            if ($row -eq 0) {
                $canvas.DrawImage($ref, $dest, $refCrops[$col], [System.Drawing.GraphicsUnit]::Pixel)
            } else {
                $stage = @('before', 'after')[$row - 1]
                $frame = [System.Drawing.Bitmap]::new((Join-Path $root "$stage/$($views[$col]).png"))
                try {
                    $canvas.DrawImage($frame, $dest, $renderCrop, [System.Drawing.GraphicsUnit]::Pixel)
                } finally {
                    $frame.Dispose()
                }
            }
        }
    }
    $sheet.Save((Join-Path $root 'reference_comparison.png'), [System.Drawing.Imaging.ImageFormat]::Png)
} finally {
    foreach ($resource in @($ref, $canvas, $label, $title, $ink, $dim, $sheet)) {
        $resource.Dispose()
    }
}
