# Génère toutes les déclinaisons du logo officiel OnGère à partir de
# assets/images/logo/logo_OG.png, SANS modifier le dessin : retrait des marges
# transparentes, redimensionnement haute qualité, fond uni pour les icônes
# qui l'exigent (iOS, PWA, Android). L'original n'est jamais modifié.
#
# Usage (racine du projet) :  powershell -ExecutionPolicy Bypass -File tool\generate_logo_assets.ps1
param([string]$Root = (Resolve-Path "$PSScriptRoot\..").Path)

Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = 'Stop'

$srcPath = Join-Path $Root 'assets\images\logo\logo_OG.png'
$src = [System.Drawing.Bitmap]::FromFile($srcPath)

# 1. Cadre utile : plus petit rectangle contenant les pixels visibles.
$minX = $src.Width; $minY = $src.Height; $maxX = 0; $maxY = 0
for ($y = 0; $y -lt $src.Height; $y++) {
  for ($x = 0; $x -lt $src.Width; $x++) {
    if ($src.GetPixel($x, $y).A -gt 8) {
      if ($x -lt $minX) { $minX = $x }; if ($x -gt $maxX) { $maxX = $x }
      if ($y -lt $minY) { $minY = $y }; if ($y -gt $maxY) { $maxY = $y }
    }
  }
}
$crop = New-Object System.Drawing.Rectangle $minX, $minY, ($maxX - $minX + 1), ($maxY - $minY + 1)
Write-Host ("Cadre utile du logo : {0}x{1} a ({2},{3})" -f $crop.Width, $crop.Height, $crop.X, $crop.Y)

function New-Canvas([int]$w, [int]$h, $bg, [bool]$alpha) {
  $fmt = if ($alpha) { [System.Drawing.Imaging.PixelFormat]::Format32bppArgb } else { [System.Drawing.Imaging.PixelFormat]::Format24bppRgb }
  $bmp = New-Object System.Drawing.Bitmap $w, $h, $fmt
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
  $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
  $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
  if ($bg) { $g.Clear($bg) } else { $g.Clear([System.Drawing.Color]::Transparent) }
  return @($bmp, $g)
}

# Place le logo (cadre utile) centré, en occupant au plus $ratio de la largeur
# et de la hauteur. Proportions conservées.
function Save-Logo([string]$rel, [int]$w, [int]$h, [double]$ratio, $bg) {
  $alpha = -not $bg
  $bmp, $g = New-Canvas $w $h $bg $alpha
  $scale = [Math]::Min(($w * $ratio) / $crop.Width, ($h * $ratio) / $crop.Height)
  $dw = [int][Math]::Round($crop.Width * $scale); $dh = [int][Math]::Round($crop.Height * $scale)
  $dest = New-Object System.Drawing.Rectangle ([int](($w - $dw) / 2)), ([int](($h - $dh) / 2)), $dw, $dh
  $attr = New-Object System.Drawing.Imaging.ImageAttributes
  $attr.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)
  $g.DrawImage($src, $dest, $crop.X, $crop.Y, $crop.Width, $crop.Height, [System.Drawing.GraphicsUnit]::Pixel, $attr)
  $out = Join-Path $Root $rel
  New-Item -ItemType Directory -Force -Path (Split-Path $out) | Out-Null
  $bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose(); $bmp.Dispose()
  Write-Host ("{0,-62} {1}x{2}  {3} Ko" -f $rel, $w, $h, [int]((Get-Item $out).Length / 1024))
}

$white = [System.Drawing.Color]::White
$dark  = [System.Drawing.Color]::FromArgb(255, 15, 23, 42)   # #0F172A (fond du démarrage)
$wordH = [int][Math]::Round($crop.Height * 768 / $crop.Width)

# Application Flutter (fond transparent, logo entier sans marge).
Save-Logo 'assets\images\logo\logo_ongere.png' 768 $wordH 1.0 $null

# Web : démarrage, bannière d'installation, page « devenir prestataire ».
Save-Logo 'web\logo.png' 480 ([int][Math]::Round($crop.Height * 480 / $crop.Width)) 1.0 $null

# Favicon (onglet du navigateur) : transparent.
Save-Logo 'web\favicon.png' 64 64 0.96 $null

# Icônes PWA (fond blanc), « maskable » avec la zone de sécurité de 80 %.
Save-Logo 'web\icons\Icon-192.png' 192 192 0.88 $white
Save-Logo 'web\icons\Icon-512.png' 512 512 0.88 $white
Save-Logo 'web\icons\Icon-maskable-192.png' 192 192 0.70 $white
Save-Logo 'web\icons\Icon-maskable-512.png' 512 512 0.70 $white
Save-Logo 'web\icons\apple-touch-icon.png' 180 180 0.86 $white
# Noms versionnés (référencés par manifest.json et index.html) : une nouvelle
# adresse force la mise à jour de l'icône des applications déjà installées.
# Les anciens noms restent servis pour les appareils qui les demandent encore.
Save-Logo 'web\icons\ongere-192.png' 192 192 0.88 $white
Save-Logo 'web\icons\ongere-512.png' 512 512 0.88 $white
Save-Logo 'web\icons\ongere-maskable-192.png' 192 192 0.70 $white
Save-Logo 'web\icons\ongere-maskable-512.png' 512 512 0.70 $white
Save-Logo 'web\icons\ongere-apple-touch-180.png' 180 180 0.86 $white

# Aperçu de partage (réseaux sociaux, messageries) 1200x630.
Save-Logo 'web\og-image.png' 1200 630 0.72 $dark

# Android (icône d'application).
$android = @{ 'mdpi' = 48; 'hdpi' = 72; 'xhdpi' = 96; 'xxhdpi' = 144; 'xxxhdpi' = 192 }
foreach ($k in $android.Keys) { Save-Logo "android\app\src\main\res\mipmap-$k\ic_launcher.png" $android[$k] $android[$k] 0.88 $white }

# iOS (opaque obligatoire) : taille déduite du nom « Icon-App-WxW@Nx.png ».
Get-ChildItem (Join-Path $Root 'ios\Runner\Assets.xcassets\AppIcon.appiconset') -Filter 'Icon-App-*.png' | ForEach-Object {
  if ($_.Name -match 'Icon-App-([\d.]+)x[\d.]+@(\d)x\.png') {
    $px = [int][Math]::Round([double]$Matches[1] * [int]$Matches[2])
    Save-Logo ("ios\Runner\Assets.xcassets\AppIcon.appiconset\" + $_.Name) $px $px 0.88 $white
  }
}

# macOS : « app_icon_N.png ».
Get-ChildItem (Join-Path $Root 'macos\Runner\Assets.xcassets\AppIcon.appiconset') -Filter 'app_icon_*.png' | ForEach-Object {
  if ($_.Name -match 'app_icon_(\d+)\.png') {
    $px = [int]$Matches[1]
    Save-Logo ("macos\Runner\Assets.xcassets\AppIcon.appiconset\" + $_.Name) $px $px 0.88 $white
  }
}

$src.Dispose()
Write-Host 'Termine.'
