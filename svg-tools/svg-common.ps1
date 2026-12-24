# Shared by render-svg.ps1 and check-svg.ps1, which dot-source it.

function Find-Browser {
    $hit = @(
        foreach ($base in $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:LOCALAPPDATA) {
            if ($base) { "$base\Google\Chrome\Application\chrome.exe"; "$base\Microsoft\Edge\Application\msedge.exe" }
        }
    ) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (-not $hit) { throw 'No Chrome or Edge found. Pass -Browser with the path to chrome.exe or msedge.exe.' }
    return $hit
}

# 'pwsh -File' hands a list over as one string ("a.svg,b.svg"), so lists are split here as well.
function Split-List([string[]] $Values) {
    foreach ($v in $Values) {
        if (Test-Path -LiteralPath $v) { $v; continue }
        foreach ($part in $v.Split(',')) { $part = $part.Trim().Trim('"', "'"); if ($part) { $part } }
    }
}

function Resolve-SvgFiles([string[]] $Values) {
    foreach ($item in Split-List $Values) {
        $path = $item -replace '^/([A-Za-z])/', '$1:/'                      # Git Bash spells C:\ as /c/
        if (Test-Path -LiteralPath $path -PathType Leaf) { Get-Item -LiteralPath $path; continue }
        $found = @(Get-ChildItem -Path $path -File -ErrorAction SilentlyContinue)
        if ($found.Count -gt 0) { $found; continue }
        $hint = if ($path.Contains('$')) { ' The variable was never filled in: in PowerShell, start the command with & instead of pwsh -File.' } else { '' }
        throw "No file matches '$path'.$hint"
    }
}

# An SVG copied out of a web page often has no xmlns. A browser then refuses to load it as an image, so add it.
function Read-SvgText([IO.FileInfo] $File) {
    $text = [IO.File]::ReadAllText($File.FullName)
    $root = [regex]::Match($text, '<svg\b[^>]*>', 'IgnoreCase')
    if (-not $root.Success) { return $text }
    $add = ''
    if ($root.Value -notmatch '\sxmlns\s*=') { $add += ' xmlns="http://www.w3.org/2000/svg"' }
    if ($text -match '\sxlink:' -and $root.Value -notmatch 'xmlns:xlink') { $add += ' xmlns:xlink="http://www.w3.org/1999/xlink"' }
    return $text.Insert($root.Index + 4, $add)
}

# Opens a page whose script fills <script id="result"> with JSON, and returns that JSON as text.
# Each call gets its own folder and browser profile: two runs that share them read each other's results.
function Invoke-BrowserPage([string] $Browser, [string] $Script, [object] $Data) {
    $temp = [IO.Path]::GetTempPath()
    Get-ChildItem -LiteralPath $temp -Directory -Filter 'svg-tools-run-*' -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-1) } |
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    $dir = Join-Path $temp ('svg-tools-run-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $dir | Out-Null
    try {
        # the SVG text travels inside the page as JSON, so the browser reads nothing else from disk
        $json = (ConvertTo-Json -InputObject $Data -Depth 5 -Compress).Replace('</', '<\/')
        $html = '<!doctype html><html><head><meta charset="utf-8"></head><body>' +
            '<script id="data" type="application/json">' + $json + '</script>' +
            '<script id="result" type="application/json"></script>' +
            "<script>`n$Script`n</script></body></html>"
        $page = Join-Path $dir 'page.html'
        [IO.File]::WriteAllText($page, $html)
        $start = [Diagnostics.ProcessStartInfo]::new($Browser)
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        $start.StandardOutputEncoding = [Text.Encoding]::UTF8
        foreach ($a in @(
                '--headless=new', '--disable-gpu', '--no-first-run', '--no-default-browser-check', '--disable-extensions',
                '--disable-sync', '--disable-component-update', '--disable-background-networking',
                '--force-device-scale-factor=1', "--user-data-dir=$dir\profile", '--virtual-time-budget=60000',
                '--dump-dom', ([Uri]$page).AbsoluteUri)) { $start.ArgumentList.Add($a) }
        $run = [Diagnostics.Process]::Start($start)
        # the pipes close only when the browser's helper processes have ended too, so the output is complete
        $output = $run.StandardOutput.ReadToEndAsync()
        $log = $run.StandardError.ReadToEndAsync()
        if (-not [Threading.Tasks.Task]::WaitAll(@($output, $log), 120000)) { $run.Kill($true); throw 'The browser did not finish within 2 minutes.' }
        $run.WaitForExit()
        $found = [regex]::Match($output.Result, '<script id="result" type="application/json">(.+?)</script>', 'Singleline')
        if (-not $found.Success) {
            throw "The browser (exit code $($run.ExitCode)) returned no result. Its log: $(($log.Result.Trim() -split '\r?\n' | Select-Object -Last 5) -join ' ')"
        }
        return $found.Groups[1].Value
    } finally {
        Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# Page code both tools need: turn SVG text into a parsed root with a known viewBox, and text into an image.
$SharedJs = @'
function parseSvg(text) {
  const doc = new DOMParser().parseFromString(text, 'image/svg+xml');
  const bad = doc.querySelector('parsererror');
  if (bad) throw new Error('not valid SVG: ' + (bad.querySelector('div') || bad).textContent.trim().split('\n')[0]);
  const root = doc.documentElement;
  if (root.localName !== 'svg') throw new Error('no <svg> element found');
  let box = (root.getAttribute('viewBox') || '').trim(), noViewBox = false;
  if (!box) {
    const w = parseFloat(root.getAttribute('width')), h = parseFloat(root.getAttribute('height'));
    if (!(w > 0 && h > 0)) throw new Error('the root <svg> has no viewBox');
    noViewBox = true;
    box = '0 0 ' + w + ' ' + h;
    root.setAttribute('viewBox', box);
  }
  const n = box.split(/[\s,]+/).map(Number);
  if (n.length !== 4 || n.some(v => !Number.isFinite(v)) || n[2] <= 0 || n[3] <= 0) {
    throw new Error('viewBox "' + box + '" needs four numbers and a positive size');
  }
  root.style.removeProperty('width'); root.style.removeProperty('height');
  return { root, noViewBox, x: n[0], y: n[1], w: n[2], h: n[3] };
}
function loadImage(text) {
  return new Promise((resolve, reject) => {
    const url = URL.createObjectURL(new Blob([text], { type: 'image/svg+xml' }));
    const img = new Image();
    img.onload = () => { URL.revokeObjectURL(url); resolve(img); };
    img.onerror = () => { URL.revokeObjectURL(url); reject(new Error('the browser could not draw this SVG')); };
    img.src = url;
  });
}
function finish(result) {
  document.getElementById('result').textContent = JSON.stringify(result).replace(/</g, '\\u003c');
}
'@
