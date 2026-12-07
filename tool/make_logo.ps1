# Generates the NHS ERP logo for in-app, Android launcher and web icons.
# Run from the project root:  powershell -ExecutionPolicy Bypass -File tool\make_logo.ps1
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot

function New-Logo([int]$size, [string]$path, [bool]$rounded) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.TextRenderingHint = 'AntiAliasGridFit'
    $g.ScaleTransform($size / 512.0, $size / 512.0)

    $rect = New-Object System.Drawing.Rectangle 0, 0, 512, 512
    $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect,
        ([System.Drawing.Color]::FromArgb(37, 99, 235)), ([System.Drawing.Color]::FromArgb(23, 37, 84)), 45.0
    if ($rounded) {
        $p = New-Object System.Drawing.Drawing2D.GraphicsPath
        $d = 224
        $p.AddArc(0, 0, $d, $d, 180, 90); $p.AddArc(512 - $d, 0, $d, $d, 270, 90)
        $p.AddArc(512 - $d, 512 - $d, $d, $d, 0, 90); $p.AddArc(0, 512 - $d, $d, $d, 90, 90)
        $p.CloseFigure()
        $g.FillPath($bg, $p)
    } else {
        $g.FillRectangle($bg, $rect)
    }

    # Rising bars
    $white = [System.Drawing.Brushes]::White
    $accent = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(125, 211, 252))
    $g.FillRectangle($accent, 172, 160, 44, 60)
    $g.FillRectangle($accent, 234, 128, 44, 92)
    $g.FillRectangle($white, 296, 92, 44, 128)

    $fmt = New-Object System.Drawing.StringFormat
    $fmt.Alignment = 'Center'; $fmt.LineAlignment = 'Center'
    $big = New-Object System.Drawing.Font 'Segoe UI', 130, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
    $small = New-Object System.Drawing.Font 'Segoe UI', 52, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
    $g.DrawString('NHS', $big, $white, (New-Object System.Drawing.RectangleF 0, 222, 512, 150), $fmt)
    $g.DrawString('E R P', $small, $accent, (New-Object System.Drawing.RectangleF 0, 360, 512, 70), $fmt)

    $dir = Split-Path -Parent $path
    New-Item -ItemType Directory -Force $dir | Out-Null
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
}

New-Logo 512 "$root\assets\logo.png" $true

$android = @{ mdpi = 48; hdpi = 72; xhdpi = 96; xxhdpi = 144; xxxhdpi = 192 }
foreach ($k in $android.Keys) {
    New-Logo $android[$k] "$root\android\app\src\main\res\mipmap-$k\ic_launcher.png" $true
}

New-Logo 32  "$root\web\favicon.png" $true
New-Logo 192 "$root\web\icons\Icon-192.png" $true
New-Logo 512 "$root\web\icons\Icon-512.png" $true
New-Logo 192 "$root\web\icons\Icon-maskable-192.png" $false
New-Logo 512 "$root\web\icons\Icon-maskable-512.png" $false
