param(
    [string]$Output = "$PSScriptRoot\..\VRChatFriendTracker\Resources\Assets.xcassets\AppIcon.appiconset\AppIcon-1024.png"
)

Add-Type -AssemblyName System.Drawing

$size = 1024
$bitmap = [System.Drawing.Bitmap]::new(
    $size,
    $size,
    [System.Drawing.Imaging.PixelFormat]::Format24bppRgb
)
$graphics = [System.Drawing.Graphics]::FromImage($bitmap)
$graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

$rect = [System.Drawing.Rectangle]::new(0, 0, $size, $size)
$background = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
    $rect,
    [System.Drawing.Color]::FromArgb(255, 48, 25, 108),
    [System.Drawing.Color]::FromArgb(255, 20, 67, 133),
    38
)
$graphics.FillRectangle($background, $rect)

function New-SolidBrush([int]$R, [int]$G, [int]$B, [int]$A = 255) {
    return [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb($A, $R, $G, $B))
}

function New-Pen([int]$R, [int]$G, [int]$B, [int]$A, [float]$Width) {
    $pen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb($A, $R, $G, $B), $Width)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    return $pen
}

$glow = New-SolidBrush 87 175 255 28
$graphics.FillEllipse($glow, 510, -190, 760, 760)
$graphics.FillEllipse($glow, -260, 520, 680, 680)
$glow.Dispose()

$radarPen1 = New-Pen 125 220 255 58 24
$radarPen2 = New-Pen 125 220 255 34 18
$graphics.DrawArc($radarPen1, 116, 116, 792, 792, -125, 250)
$graphics.DrawArc($radarPen2, 214, 214, 596, 596, -125, 250)
$graphics.DrawArc($radarPen2, 314, 314, 396, 396, -125, 250)
$radarPen1.Dispose()
$radarPen2.Dispose()

$white = New-SolidBrush 250 252 255 245
$softWhite = New-SolidBrush 250 252 255 178
$edge = New-Pen 255 255 255 68 10

$graphics.FillEllipse($white, 300, 278, 176, 176)
$graphics.FillEllipse($softWhite, 536, 324, 142, 142)

$backBody = [System.Drawing.Drawing2D.GraphicsPath]::new()
$backBody.AddArc(260, 430, 270, 270, 180, 180)
$backBody.AddArc(360, 530, 170, 170, 0, 180)
$backBody.CloseFigure()
$graphics.FillPath($white, $backBody)

$frontBody = [System.Drawing.Drawing2D.GraphicsPath]::new()
$frontBody.AddArc(500, 466, 232, 232, 180, 180)
$frontBody.AddArc(584, 552, 150, 150, 0, 180)
$frontBody.CloseFigure()
$graphics.FillPath($softWhite, $frontBody)

$onlineGlow = New-SolidBrush 114 255 171 80
$graphics.FillEllipse($onlineGlow, 612, 242, 148, 148)
$onlineGlow.Dispose()
$online = New-SolidBrush 91 235 151 255
$graphics.FillEllipse($online, 646, 276, 80, 80)
$graphics.DrawEllipse($edge, 646, 276, 80, 80)

$ringPen = New-Pen 255 255 255 42 8
$graphics.DrawEllipse($ringPen, 300, 278, 176, 176)
$graphics.DrawEllipse($ringPen, 536, 324, 142, 142)
$ringPen.Dispose()

$white.Dispose()
$softWhite.Dispose()
$edge.Dispose()
$online.Dispose()
$backBody.Dispose()
$frontBody.Dispose()
$background.Dispose()
$graphics.Dispose()

$directory = Split-Path -Parent $Output
if (-not (Test-Path -LiteralPath $directory)) {
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
}
$bitmap.Save($Output, [System.Drawing.Imaging.ImageFormat]::Png)
$bitmap.Dispose()
Write-Output "Created $Output"
