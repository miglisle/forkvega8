# Gera o icone, compila o ForkVega8.exe e monta dist\ForkVega8-vX.zip para a pagina de Releases.
# -Bin: pasta com os binarios ja compilados (runtime\, modmenu\, trainer\ e rx580\skip).
# Padrao: a pasta ForkVega8 ao lado deste repositorio (a instalacao local).
param([string]$Version = '1.0', [string]$Bin = (Join-Path (Split-Path (Split-Path $PSScriptRoot)) 'ForkVega8'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path $PSScriptRoot
$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force $dist | Out-Null

# Icone: quadrado escuro com "V8" vermelho, nos tamanhos 16/32/48/256.
$ico = Join-Path $PSScriptRoot 'icon.ico'
$sizes = 16, 32, 48, 256
$pngs = foreach ($s in $sizes) {
  $bmp = New-Object Drawing.Bitmap $s, $s
  $g = [Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'
  $g.Clear([Drawing.Color]::FromArgb(24, 26, 32))
  $font = New-Object Drawing.Font 'Segoe UI', ($s * 0.42), ([Drawing.FontStyle]::Bold), ([Drawing.GraphicsUnit]::Pixel)
  $fmt = New-Object Drawing.StringFormat -Property @{ Alignment = 'Center'; LineAlignment = 'Center' }
  $g.DrawString('V8', $font, (New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(232, 80, 60))), (New-Object Drawing.RectangleF 0, 0, $s, $s), $fmt)
  $g.Dispose(); $ms = New-Object IO.MemoryStream; $bmp.Save($ms, [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose(); , $ms.ToArray()
}
$fs = [IO.File]::Create($ico); $w = New-Object IO.BinaryWriter $fs
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$off = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
  $s = $sizes[$i]; $b = if ($s -ge 256) { 0 } else { $s }
  $w.Write([byte]$b); $w.Write([byte]$b); $w.Write([byte]0); $w.Write([byte]0)
  $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$pngs[$i].Length); $w.Write([uint32]$off); $off += $pngs[$i].Length
}
foreach ($p in $pngs) { $w.Write($p) }
$w.Close()

# Compila com o csc.exe do .NET Framework que vem no Windows.
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$exe = Join-Path $dist 'ForkVega8.exe'
& $csc /nologo /target:winexe /optimize+ "/win32icon:$ico" "/out:$exe" /r:System.Windows.Forms.dll (Join-Path $PSScriptRoot 'Launcher.cs')
if ($LASTEXITCODE -ne 0) { throw 'csc falhou' }

# Zip da release: o exe + o que ele precisa ao lado.
$stage = Join-Path $dist 'ForkVega8'
Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue
New-Item -ItemType Directory $stage | Out-Null
Copy-Item $exe, (Join-Path $root 'ForkVega8.ps1'), (Join-Path $root 'base_env.txt'), (Join-Path $root 'README.md'), (Join-Path $root 'LICENSE') $stage
# Binarios: runtime, menu Numpad 0, trainer F4 e listas de efeitos.
if (-not (Test-Path (Join-Path $Bin 'runtime\victory.exe'))) { throw "nao achei $Bin\runtime\victory.exe (use -Bin)" }
New-Item -ItemType Directory (Join-Path $stage 'runtime'), (Join-Path $stage 'rx580') | Out-Null
Copy-Item (Join-Path $Bin 'runtime\victory.exe') (Join-Path $stage 'runtime')
Copy-Item (Join-Path $Bin 'runtime\D3D12'), (Join-Path $Bin 'runtime\shader-replace') (Join-Path $stage 'runtime') -Recurse
New-Item -ItemType Directory (Join-Path $stage 'modmenu') | Out-Null
Copy-Item (Join-Path $Bin 'modmenu\*') (Join-Path $stage 'modmenu') -Exclude '*.pdb'
Copy-Item (Join-Path $Bin 'trainer') $stage -Recurse
Copy-Item (Join-Path $Bin 'rx580\skip') (Join-Path $stage 'rx580') -Recurse
Copy-Item (Join-Path $root 'NOTICES.txt') $stage
$zip = Join-Path $dist "ForkVega8-v$Version.zip"
Remove-Item $zip -ErrorAction SilentlyContinue
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip
Remove-Item -Recurse -Force $stage
"pronto: $zip"
