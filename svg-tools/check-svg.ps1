<#
.SYNOPSIS
  Checks SVG files for mechanical problems: shapes drawn outside the viewBox (they get clipped) and tiny
  floating specks. Also reports how much of the box the art fills. Uses the Chrome or Edge already installed.
.DESCRIPTION
  Each file is drawn again with a margin around its viewBox, so anything outside the box shows up. Connected
  pixels are then measured. Coordinates are in the file's own viewBox units.
  Exit code 1 means at least one file has an error.

  A detached piece is a speck (error) when it is smaller than 2% of the box, and worth a look (warning) below 5%.
  -Speck sets the error size in units instead, and -Speck 0 turns the speck check off.
  Overhangs shallower than -Tolerance units are warnings.
.EXAMPLE
  & .\check-svg.ps1 -Path new-icon.svg, new-badge.svg
.EXAMPLE
  & .\check-svg.ps1 -Path icons\*.svg -Json
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory, Position = 0)] [string[]] $Path,
    [Parameter(ValueFromRemainingArguments)] [string[]] $MorePaths = @(),
    [double] $Speck = -1,
    [double] $Tolerance = 0.5,
    [switch] $Json,
    [string] $Browser
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'svg-common.ps1')
if (-not $Browser) { $Browser = Find-Browser }

$files = @(Resolve-SvgFiles ($Path + $MorePaths))
$data = @{
    speck     = $Speck
    tolerance = $Tolerance
    files     = @(foreach ($f in $files) { @{ name = $f.Name; svg = (Read-SvgText $f); hadNamespace = [IO.File]::ReadAllText($f.FullName) -match '<svg\b[^>]*\sxmlns\s*=' } })
}

$script = $SharedJs + @'

const ALPHA = 40;        // a pixel counts as drawn when its alpha is at least this (0-255)
const TARGET = 1000;     // rough width of the analysis canvas in pixels, so small icons still get detail
const data = JSON.parse(document.getElementById('data').textContent);
const TOL = data.tolerance;

const round1 = v => Math.round(v * 10) / 10;
const round2 = v => Math.round(v * 100) / 100;

async function checkOne(file) {
  const issues = [];
  const vb = parseSvg(file.svg);
  if (!file.hadNamespace) issues.push({ level: 'warn', text: 'no xmlns: draws inline in a web page, but not as a file or an <img>' });
  if (vb.noViewBox) issues.push({ level: 'warn', text: 'no viewBox: it will not scale (used width and height)' });

  const longest = Math.max(vb.w, vb.h);
  const pad = longest * 0.1;                                                 // margin around the box, in units
  const S = TARGET / (longest + 2 * pad);                                    // pixels per unit
  const W = Math.round((vb.w + 2 * pad) * S), H = Math.round((vb.h + 2 * pad) * S);

  // the drawing sits inside a larger one, so sizes in % still refer to its own box
  vb.root.setAttribute('x', vb.x); vb.root.setAttribute('y', vb.y);
  vb.root.setAttribute('width', vb.w); vb.root.setAttribute('height', vb.h);
  vb.root.style.setProperty('overflow', 'visible', 'important');
  const padded = '<svg xmlns="http://www.w3.org/2000/svg" width="' + W + '" height="' + H + '" viewBox="' +
    [vb.x - pad, vb.y - pad, vb.w + 2 * pad, vb.h + 2 * pad].join(' ') + '">' +
    new XMLSerializer().serializeToString(vb.root) + '</svg>';
  const img = await loadImage(padded);
  const canvas = document.createElement('canvas');
  canvas.width = W; canvas.height = H;
  const ctx = canvas.getContext('2d', { willReadFrequently: true });
  ctx.drawImage(img, 0, 0, W, H);
  const rgba = ctx.getImageData(0, 0, W, H).data;

  // the real box in pixels; everything outside it is the margin
  const bx0 = Math.round(pad * S), by0 = Math.round(pad * S);
  const bx1 = Math.round((pad + vb.w) * S), by1 = Math.round((pad + vb.h) * S);
  const on = new Uint8Array(W * H);
  for (let i = 0; i < on.length; i++) on[i] = rgba[i * 4 + 3] >= ALPHA ? 1 : 0;

  // connected pieces (8 neighbours): size, extent, and how much of each lies outside the box
  const label = new Int32Array(on.length), stack = new Int32Array(on.length), pieces = [];
  for (let start = 0; start < on.length; start++) {
    if (!on[start] || label[start]) continue;
    const id = pieces.length + 1;
    const p = { area: 0, minX: W, minY: H, maxX: -1, maxY: -1, out: 0, oMinX: W, oMinY: H, oMaxX: -1, oMaxY: -1 };
    let top = 0;
    stack[top++] = start; label[start] = id;
    while (top > 0) {
      const q = stack[--top];
      const x = q % W, y = (q - x) / W;
      p.area++;
      p.minX = Math.min(p.minX, x); p.maxX = Math.max(p.maxX, x);
      p.minY = Math.min(p.minY, y); p.maxY = Math.max(p.maxY, y);
      if (x < bx0 || x >= bx1 || y < by0 || y >= by1) {
        p.out++;
        p.oMinX = Math.min(p.oMinX, x); p.oMaxX = Math.max(p.oMaxX, x);
        p.oMinY = Math.min(p.oMinY, y); p.oMaxY = Math.max(p.oMaxY, y);
      }
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          const nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
          const n = ny * W + nx;
          if (on[n] && !label[n]) { label[n] = id; stack[top++] = n; }
        }
      }
    }
    pieces.push(p);
  }
  pieces.sort((a, b) => b.area - a.area);

  // pixel -> viewBox units
  const ux = px => vb.x - pad + px / S;
  const uy = py => vb.y - pad + py / S;
  const range = (lo, hi, f) => round1(f(lo)) + '..' + round1(f(hi + 1));
  if (pieces.length === 0) issues.push({ level: 'error', text: 'nothing is drawn' });

  // ink on the outer ring of the margin means it runs past what this check can see
  let runsPastMargin = false;
  for (let x = 0; x < W && !runsPastMargin; x++) if (on[x] || on[(H - 1) * W + x]) runsPastMargin = true;
  for (let y = 0; y < H && !runsPastMargin; y++) if (on[y * W] || on[y * W + W - 1]) runsPastMargin = true;
  if (runsPastMargin) issues.push({ level: 'error', text: 'runs past the checked margin, so it is clipped' });

  const speckError = data.speck >= 0 ? data.speck : longest * 0.02;
  const speckWarn = data.speck >= 0 ? data.speck : longest * 0.05;
  pieces.forEach((p, i) => {
    if (p.out > 0) {
      const depth = Math.max(bx0 - p.oMinX, p.oMaxX - (bx1 - 1), by0 - p.oMinY, p.oMaxY - (by1 - 1)) / S;  // how far it reaches past the box, in units
      const where = range(p.oMinX, p.oMaxX, ux) + ' x ' + range(p.oMinY, p.oMaxY, uy);
      if (depth < TOL) issues.push({ level: 'warn', text: 'overhangs the box by ' + round2(depth) + ' units at ' + where });
      else issues.push({ level: 'error', text: 'outside the viewBox: ' + round1(p.out / (S * S)) + ' square units reach ' + where + ' (it gets clipped)' });
    } else if (i > 0) {
      const w = (p.maxX - p.minX + 1) / S, h = (p.maxY - p.minY + 1) / S;
      const at = '(' + round1(ux((p.minX + p.maxX + 1) / 2)) + ', ' + round1(uy((p.minY + p.maxY + 1) / 2)) + ')';
      const what = round2(w) + ' x ' + round2(h) + ' units at ' + at;
      if (Math.max(w, h) < speckError) issues.push({ level: 'error', text: 'floating speck ' + what + ', not joined to the main shape' });
      else if (Math.max(w, h) < speckWarn) issues.push({ level: 'warn', text: 'tiny separate piece ' + what + ' (fine if intended)' });
      else issues.push({ level: 'info', text: 'separate piece ' + what });
    }
  });

  // ink on the box edge is allowed, but it is tight: any shift or scale-up will clip it
  const sides = [];
  let left = 0, right = 0, top = 0, bottom = 0;
  for (let y = by0; y < by1; y++) { if (on[y * W + bx0]) left++; if (on[y * W + bx1 - 1]) right++; }
  for (let x = bx0; x < bx1; x++) { if (on[by0 * W + x]) top++; if (on[(by1 - 1) * W + x]) bottom++; }
  if (left) sides.push('left');
  if (right) sides.push('right');
  if (top) sides.push('top');
  if (bottom) sides.push('bottom');
  if (sides.length) issues.push({ level: 'warn', text: 'touches the ' + sides.join(', ') + ' edge of the box (tight; fine if intended)' });

  let ink = null;
  if (pieces.length) {
    const x0 = ux(Math.min(...pieces.map(p => p.minX))), x1 = ux(Math.max(...pieces.map(p => p.maxX)) + 1);
    const y0 = uy(Math.min(...pieces.map(p => p.minY))), y1 = uy(Math.max(...pieces.map(p => p.maxY)) + 1);
    ink = { x0: round1(x0), y0: round1(y0), x1: round1(x1), y1: round1(y1),
      fillsWidth: Math.round(100 * (x1 - x0) / vb.w), fillsHeight: Math.round(100 * (y1 - y0) / vb.h) };
  }
  return { ok: !issues.some(i => i.level === 'error'), viewBox: [vb.x, vb.y, vb.w, vb.h].join(' '), ink, issues };
}

(async () => {
  const results = [];
  for (const file of data.files) {
    try { results.push(await checkOne(file)); }
    catch (e) { results.push({ ok: false, viewBox: '', ink: null, issues: [{ level: 'error', text: String(e.message || e) }] }); }
  }
  finish(results);
})();
'@

$raw = @(Invoke-BrowserPage $Browser $script $data | ConvertFrom-Json)
if ($raw.Count -ne $files.Count) { throw "Asked for $($files.Count) files but got $($raw.Count) results." }
$results = @(for ($i = 0; $i -lt $files.Count; $i++) {
    [pscustomobject][ordered]@{ name = $files[$i].Name; path = $files[$i].FullName; ok = $raw[$i].ok; viewBox = $raw[$i].viewBox; ink = $raw[$i].ink; issues = @($raw[$i].issues) }
})

if ($Json) {
    ConvertTo-Json -InputObject $results -Depth 6
} else {
    foreach ($r in $results) {
        $size = if ($r.ink) { "   ink $($r.ink.x0)..$($r.ink.x1) x $($r.ink.y0)..$($r.ink.y1), fills $($r.ink.fillsWidth)% x $($r.ink.fillsHeight)% of the box" } else { '' }
        '{0}  {1}   viewBox {2}{3}' -f $(if ($r.ok) { 'PASS' } else { 'FAIL' }), $r.name, $r.viewBox, $size
        foreach ($i in $r.issues) { '      {0,-5} {1}' -f $i.level.ToUpper(), $i.text }
    }
}
if (@($results | Where-Object { -not $_.ok }).Count -gt 0) { exit 1 }
