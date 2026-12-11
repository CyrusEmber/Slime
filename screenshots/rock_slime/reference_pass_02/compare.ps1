$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing.Common

function Write-ReviewSheet {
    param(
        [string]$Title,
        [string[]]$Labels,
        [string[]]$Stages,
        [string]$Name,
        [int]$Width
    )
    $height = [int][Math]::Round($Width * 0.77)
    $gap = 7
    $top = 92
    $left = 125
    $sheet = [System.Drawing.Bitmap]::new(($left + 3*($Width + $gap) + 10), ($top + $Labels.Count*($height + $gap) + 10))
    $canvas = [System.Drawing.Graphics]::FromImage($sheet)
    $canvas.Clear([System.Drawing.Color]::FromArgb(30, 27, 25))
    $canvas.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $canvas.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $label = [System.Drawing.Font]::new('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
    $heading = [System.Drawing.Font]::new('Segoe UI', 22, [System.Drawing.FontStyle]::Bold)
    $ink = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(242, 233, 220))
    $dim = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(193, 180, 162))
    $reference = [System.Drawing.Bitmap]::new('D:\Slime\ref\PureStoneSlime.png')
    $refCrops = @(
        [System.Drawing.Rectangle]::new(832, 58, 204, 157),
        [System.Drawing.Rectangle]::new(1070, 58, 204, 157),
        [System.Drawing.Rectangle]::new(1300, 58, 204, 157)
    )
    $renderCrop = [System.Drawing.Rectangle]::new(67, 58, 666, 513)
    $views = @('front', 'side', 'back')
    try {
        $canvas.DrawString($Title, $heading, $ink, 18, 10)
        for ($col = 0; $col -lt 3; $col++) {
            $x = $left + $col * ($Width + $gap)
            $canvas.DrawString($views[$col].ToUpperInvariant(), $label, $dim, $x, 63)
            for ($row = 0; $row -lt $Labels.Count; $row++) {
                $y = $top + $row * ($height + $gap)
                if ($col -eq 0) {
                    $canvas.DrawString($Labels[$row], $label, $ink, 16, ($y + 13))
                }
                $dst = [System.Drawing.Rectangle]::new($x, $y, $Width, $height)
                if ($Stages[$row] -eq 'reference') {
                    $canvas.DrawImage($reference, $dst, $refCrops[$col], [System.Drawing.GraphicsUnit]::Pixel)
                } else {
                    $frame = [System.Drawing.Bitmap]::new((Join-Path $PSScriptRoot "$($Stages[$row])/$($views[$col]).png"))
                    try {
                        $canvas.DrawImage($frame, $dst, $renderCrop, [System.Drawing.GraphicsUnit]::Pixel)
                    } finally {
                        $frame.Dispose()
                    }
                }
            }
        }
        $sheet.Save((Join-Path $PSScriptRoot $Name), [System.Drawing.Imaging.ImageFormat]::Png)
    } finally {
        foreach ($resource in @($reference, $canvas, $label, $heading, $ink, $dim, $sheet)) {
            $resource.Dispose()
        }
    }
}

Write-ReviewSheet -Title 'Rock Slime | Reference and Final' -Labels @('REFERENCE', 'PREVIOUS', 'FINAL') `
    -Stages @('reference', '../reference_pass_01/after', '05_final') -Name 'reference_comparison.png' -Width 402
Write-ReviewSheet -Title 'Rock Slime | Iteration Progress' -Labels @('REFERENCE', 'PREVIOUS', '02 STONE', '03 FACE', '04 CROWN', '05 PATINA') `
    -Stages @('reference', '../reference_pass_01/after', '02_stone', '03_face', '04_final', '05_final') -Name 'iteration_progress.png' -Width 350
