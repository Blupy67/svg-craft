<#
.SYNOPSIS
  Draws SVG files onto a compact PNG contact sheet, using the Chrome or Edge already installed.
.DESCRIPTION
  Every file gets one tile, with one picture per size. Sizes up to 32 px are shown twice: enlarged with hard
  pixels, so the small version can be judged, and at real size beside it. Larger sizes are shown as they are.
  A sheet stays within 1560 x 1560 px so it can be read without being shrunk; further tiles go to <Out>-2.png,
  <Out>-3.png and so on.

  -Compare puts existing art, or the previous version of the same drawing, in a tinted REFERENCE group first.
  -Silhouette fills every shape with one colour, to check whether the outline alone reads.
.EXAMPLE
  & .\render-svg.ps1 -Path new-icon.svg, new-badge.svg -Sizes 16,24,96 -Out C:\scratch\sheet.png
.EXAMPLE
  & .\render-svg.ps1 -Path new-icon.svg -Compare icons\*.svg -Sizes 24,96 -Out C:\scratch\compare.png
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory, Position = 0)] [string[]] $Path,
    [Parameter(ValueFromRemainingArguments)] [string[]] $MorePaths = @(),
    [string[]] $Compare = @(),
    [string[]] $Sizes = @('16', '24', '48', '96'),
    [string] $Out,
    [string] $Background = '#ffffff',
    [switch] $Silhouette,
    [string] $Browser
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'svg-common.ps1')
if ($Compare.Count -gt 0 -and $MorePaths.Count -gt 0) {
    throw "Separate several files with commas. These could belong to -Path or to -Compare: $($MorePaths -join ' ')"
}
$sizeList = @(foreach ($s in ($Sizes -join ',') -split '[,\s]+') {
    $n = 0
    if (-not [int]::TryParse($s, [ref]$n) -or $n -lt 1 -or $n -gt 2000) { throw "'$s' is not a size from 1 to 2000. Write sizes like this: -Sizes 16,24,96" }
    $n
})
if (-not $Browser) { $Browser = Find-Browser }
if (-not $Out) { $Out = Join-Path ([IO.Path]::GetTempPath()) "svg-sheet-$(Get-Date -Format 'yyyyMMdd-HHmmss').png" }
$outPath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath(($Out -replace '^/([A-Za-z])/', '$1:/'))
if ([IO.Path]::GetExtension($outPath) -ne '.png') { $outPath += '.png' }
New-Item -ItemType Directory -Force -Path (Split-Path $outPath) | Out-Null

$refFiles = @(if ($Compare.Count -gt 0) { Resolve-SvgFiles $Compare })
$newFiles = @(Resolve-SvgFiles ($Path + $MorePaths))
$data = @{
    sizes      = $sizeList
    background = $Background
    silhouette = [bool]$Silhouette
    groups     = @(
        if ($refFiles.Count -gt 0) { @{ title = 'REFERENCE'; ref = $true; files = @($refFiles | ForEach-Object { @{ name = $_.BaseName; svg = (Read-SvgText $_) } }) } }
        @{ title = $(if ($refFiles.Count -gt 0) { 'NEW' } else { '' }); ref = $false; files = @($newFiles | ForEach-Object { @{ name = $_.BaseName; svg = (Read-SvgText $_) } }) }
    )
}

$script = $SharedJs + @'

const data = JSON.parse(document.getElementById('data').textContent);
const MAX = 1560, PAD = 10, GAP = 14, NAME_H = 18, CAPTION_H = 16, TITLE_H = 26, FONT = '"Segoe UI", Arial, sans-serif';

const makeCanvas = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };

// the background's own colour decides whether labels are dark or light
const probe = makeCanvas(1, 1).getContext('2d');
probe.fillStyle = '#ffffff'; probe.fillRect(0, 0, 1, 1);
probe.fillStyle = data.background; probe.fillRect(0, 0, 1, 1);
const [r, g, b] = probe.getImageData(0, 0, 1, 1).data;
const isDark = 0.299 * r + 0.587 * g + 0.114 * b < 128;
const TEXT = isDark ? '#f2f2f2' : '#222222', FAINT = isDark ? '#a8a8a8' : '#777777', LINE = isDark ? '#ffffff30' : '#00000026';

// small sizes are enlarged by a whole number, so each real pixel stays one sharp block
const cells = data.sizes.map(size => {
  const zoom = size <= 32 ? Math.max(2, Math.floor(96 / size)) : 1;
  const big = size * zoom;
  return { size, zoom, big, width: zoom > 1 ? big + 6 + size : big, caption: size + ' px' + (zoom > 1 ? ' x' + zoom : '') };
});
const tallest = Math.max(...cells.map(c => c.big));
const tileW = Math.max(120, cells.reduce((sum, c) => sum + c.width, 0) + GAP * (cells.length - 1)) + 2 * PAD;
const tileH = NAME_H + tallest + CAPTION_H + 2 * PAD;

async function raster(svg, size) {
  const { root } = parseSvg(svg);
  root.setAttribute('width', size); root.setAttribute('height', size);
  const img = await loadImage(new XMLSerializer().serializeToString(root));
  const canvas = makeCanvas(size, size), ctx = canvas.getContext('2d');
  ctx.drawImage(img, 0, 0, size, size);
  if (data.silhouette) {
    ctx.globalCompositeOperation = 'source-in';
    ctx.fillStyle = isDark ? '#ffffff' : '#000000';
    ctx.fillRect(0, 0, size, size);
  }
  return canvas;
}

async function drawTile(ctx, file, x, y, ref) {
  if (ref) { ctx.fillStyle = isDark ? '#ffffff1c' : '#f4ecd2'; ctx.fillRect(x, y, tileW, tileH); }
  ctx.strokeStyle = LINE; ctx.strokeRect(x + 0.5, y + 0.5, tileW - 1, tileH - 1);
  ctx.fillStyle = TEXT; ctx.font = '600 12px ' + FONT;
  ctx.fillText(file.name, x + PAD, y + PAD + 10, tileW - 2 * PAD);
  let cx = x + PAD;
  const base = y + PAD + NAME_H + tallest;
  for (const cell of cells) {
    try {
      const art = await raster(file.svg, cell.size);
      ctx.imageSmoothingEnabled = false;
      ctx.drawImage(art, cx, base - cell.big, cell.big, cell.big);
      if (cell.zoom > 1) ctx.drawImage(art, cx + cell.big + 6, base - cell.size);
    } catch (e) {
      ctx.fillStyle = '#c62828'; ctx.font = '12px ' + FONT;
      ctx.fillText(String(e.message || e), x + PAD, base - 10, tileW - 2 * PAD);
      return file.name + ': ' + (e.message || e);
    }
    ctx.fillStyle = FAINT; ctx.font = '11px ' + FONT;
    ctx.fillText(cell.caption, cx, base + 13);
    cx += cell.width + GAP;
  }
  return null;
}

(async () => {
  const widest = Math.max(...data.groups.map(g => g.files.length));
  const columns = Math.max(1, Math.min(widest, Math.floor((MAX + GAP) / (tileW + GAP))));
  const width = columns * (tileW + GAP) - GAP;

  // place titles and tiles, starting a new page when the next row would not fit
  const pages = [];
  let page = null, y = 0;
  const open = () => { page = { items: [], height: 0 }; pages.push(page); y = 0; };
  open();
  for (const group of data.groups) {
    let column = 0;
    const title = () => { if (group.title) { page.items.push({ title: group.title, y }); y += TITLE_H; } };
    if (y > 0 && y + TITLE_H + tileH > MAX) open();
    title();
    group.files.forEach((file, i) => {
      if (column === 0 && y > 0 && y + tileH > MAX && i > 0) { open(); title(); }
      page.items.push({ file, ref: group.ref, x: column * (tileW + GAP), y });
      page.height = Math.max(page.height, y + tileH);
      if (++column === columns || i === group.files.length - 1) { column = 0; y += tileH + GAP; }
    });
  }

  const output = [], failed = [];
  for (const p of pages) {
    const canvas = makeCanvas(width, p.height), ctx = canvas.getContext('2d');
    ctx.fillStyle = '#ffffff'; ctx.fillRect(0, 0, width, p.height);
    ctx.fillStyle = data.background; ctx.fillRect(0, 0, width, p.height);
    let tiles = 0;
    for (const item of p.items) {
      if (item.title) { ctx.fillStyle = TEXT; ctx.font = '700 13px ' + FONT; ctx.fillText(item.title, 2, item.y + 17); continue; }
      const problem = await drawTile(ctx, item.file, item.x, item.y, item.ref);
      if (problem) failed.push(problem);
      tiles++;
    }
    output.push({ width, height: p.height, tiles, png: canvas.toDataURL('image/png').split(',')[1] });
  }
  finish({ pages: output, failed });
})();
'@

$result = Invoke-BrowserPage $Browser $script $data | ConvertFrom-Json
$stem = $outPath.Substring(0, $outPath.Length - 4)
for ($i = 0; $i -lt $result.pages.Count; $i++) {
    $target = if ($i -eq 0) { $outPath } else { "$stem-$($i + 1).png" }
    [IO.File]::WriteAllBytes($target, [Convert]::FromBase64String($result.pages[$i].png))
    "Wrote $target ($($result.pages[$i].width) x $($result.pages[$i].height) px, $($result.pages[$i].tiles) of $($refFiles.Count + $newFiles.Count) files)"
}
foreach ($problem in $result.failed) { "COULD NOT DRAW $problem" }
if ($result.failed.Count -gt 0) { exit 1 }
