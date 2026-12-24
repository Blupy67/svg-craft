<#
.SYNOPSIS
  Checks that the SVG tools work, and that the commands in SKILL.md run exactly as written.
.DESCRIPTION
  Draws its own test SVGs in a temporary folder, runs the checks side by side, and deletes the folder at the
  end. Never reads samples\ or your project files. Exit code 1 means a check failed.
.EXAMPLE
  pwsh -File selftest.ps1
#>
param([string] $ToolsFolder = $PSScriptRoot)      # another copy of the tools to test
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ToolsFolder).Path
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('svg-craft-selftest-' + [guid]::NewGuid().ToString('N'))
$svgDir = Join-Path $tmp 'svg'
New-Item -ItemType Directory -Path $svgDir | Out-Null

$x = 'xmlns="http://www.w3.org/2000/svg"'
$box = "$x viewBox=`"0 0 24 24`""
$art = [ordered]@{
    'circle'       = "<svg $box><circle cx=`"12`" cy=`"12`" r=`"8`" fill=`"#1e88e5`"/></svg>"
    'square'       = "<svg $box><rect x=`"4`" y=`"4`" width=`"16`" height=`"16`" fill=`"#43a047`"/></svg>"
    'triangle'     = "<svg $box><polygon points=`"12,3 21,20 3,20`" fill=`"#fb8c00`"/></svg>"
    'plus'         = "<svg $box><path fill=`"#8e24aa`" d=`"M10 4h4v6h6v4h-6v6h-4v-6H4v-4h6z`"/></svg>"
    'glow'         = "<svg $x viewBox=`"0 0 96 96`"><filter id=`"g`" x=`"-100%`" y=`"-100%`" width=`"300%`" height=`"300%`"><feGaussianBlur stdDeviation=`"6`"/></filter><circle cx=`"48`" cy=`"48`" r=`"18`" fill=`"#ffd54f`" filter=`"url(#g)`"/><circle cx=`"48`" cy=`"48`" r=`"18`" fill=`"#ffd54f`"/></svg>"
    'clipped'      = "<svg $box><rect x=`"4`" y=`"6`" width=`"16`" height=`"12`"/><rect x=`"19`" y=`"8`" width=`"9`" height=`"8`"/></svg>"
    'edge'         = "<svg $box><rect y=`"4`" width=`"24`" height=`"16`"/></svg>"
    'overhang'     = "<svg $box><circle cx=`"12`" cy=`"12`" r=`"12.3`"/></svg>"
    'speck'        = "<svg $box><circle cx=`"12`" cy=`"12`" r=`"8`"/><circle cx=`"21`" cy=`"21`" r=`".2`"/></svg>"
    'speck-big'    = "<svg $x viewBox=`"0 0 512 512`"><rect x=`"100`" y=`"100`" width=`"300`" height=`"300`"/><circle cx=`"40`" cy=`"40`" r=`"4`"/></svg>"
    'dots'         = "<svg $box><circle cx=`"5`" cy=`"12`" r=`"1.4`"/><circle cx=`"12`" cy=`"12`" r=`"1.4`"/><circle cx=`"19`" cy=`"12`" r=`"1.4`"/></svg>"
    'no-xmlns'     = '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="8"/></svg>'
    'quotes'       = "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'><circle cx='12' cy='12' r='8'/></svg>"
    'percent'      = "<svg $box><rect width=`"100%`" height=`"100%`" fill=`"#ddd`"/><circle cx=`"12`" cy=`"12`" r=`"8`"/></svg>"
    'broken'       = "<svg $box><circle cx=`"12`" cy=`"12`" r=`"8`"></svg>"
    'hidden'       = "<svg $box role=`"img`"><title>Eye</title><circle cx=`"12`" cy=`"12`" r=`"8.123456`"/><g id=`"spark`" class=`"twinkle on`" opacity=`"0`"><circle cx=`"12`" cy=`"8`" r=`"2`"/></g><path id=`"lid`" data-part=`"lid`" display=`"none`" d=`"M8 12h8`"/><g id=`"slot`"/></svg>"
    'fine-detail'  = "<svg $box><path d=`"M4.4 4.4h15.2v15.2H4.4z`" fill=`"#ccc`"/><path d=`"M11.6 6h.4v12h-.4z`"/></svg>"
}
foreach ($name in $art.Keys) { [IO.File]::WriteAllText("$svgDir\$name.svg", $art[$name]) }

# Each check throws when something is wrong. $svg is the folder of test files, $out an empty folder of its own.
$checks = [ordered]@{
    'check: clean shapes and glows pass' = {
        $r = Check circle, square, triangle, plus, glow
        Same (@($r | Where-Object ok).Count) 5
    }
    'check: clipped art fails' = {
        $r = Check clipped
        Same $r.ok $false; Has $r.issues.text 'outside the viewBox*'
    }
    'check: stray specks fail at any box size, menu dots pass' = {
        $r = Check speck, speck-big, dots
        Same ($r.ok -join ' ') 'False False True'; Has $r[0].issues.text 'floating speck*'; Has $r[1].issues.text 'floating speck*'
    }
    'check: edge touch and slight overhang only warn' = {
        $r = Check edge, overhang
        Same ($r.ok -join ' ') 'True True'; Has $r[0].issues.level 'warn'; Has $r[1].issues.text 'overhangs*'
    }
    'check: single quotes, missing xmlns and % sizes are understood' = {
        $r = Check quotes, no-xmlns, percent
        Same ($r.ok -join ' ') 'True True True'; Has $r[1].issues.text 'no xmlns*'; Same $r[2].ink.fillsWidth 100
    }
    'check: a broken file is reported, the others still run' = {
        $r = Check broken, circle
        Same ($r.ok -join ' ') 'False True'; Has $r[0].issues.text 'not valid SVG*'
    }
    'check: runs at the same time keep their own results' = {
        $jobs = foreach ($n in 'circle', 'triangle', 'plus', 'dots') { Start-Job { param($t, $f) & $t -Path $f -Json } -ArgumentList "$root\check-svg.ps1", "$svg\$n.svg" }
        $null = $jobs | Wait-Job -Timeout 60
        $names = foreach ($j in $jobs) { ((Receive-Job $j) -join "`n" | ConvertFrom-Json).name }
        Same ($names -join ' ') 'circle.svg triangle.svg plus.svg dots.svg'
    }
    'calls: lists as text (pwsh -File, Bash)' = {
        $o = pwsh -NoProfile -File "$root\render-svg.ps1" -Path "$svg\circle.svg,$svg\plus.svg" -Sizes 16,24,48,96 -Out "$out\a.png" 2>&1 | Out-String
        Same $LASTEXITCODE 0; Has $o '*2 of 2 files*'
        $o = pwsh -NoProfile -File "$root\check-svg.ps1" "$svg\circle.svg" "$svg\plus.svg" 2>&1 | Out-String
        Same $LASTEXITCODE 0; Has $o '*circle.svg*plus.svg*'
    }
    'calls: unclear input is refused with a reason' = {
        Throws { & "$root\render-svg.ps1" -Path "$svg\circle.svg" -Compare "$svg\plus.svg" "$svg\square.svg" -Out "$out\a.png" } '*commas*'
        Throws { & "$root\render-svg.ps1" -Path "$svg\circle.svg" -Sizes big -Out "$out\a.png" } '*not a size*'
        Throws { & "$root\check-svg.ps1" -Path "$svg\nothing-here.svg" } '*No file matches*'
    }
    'render: small sizes are enlarged as whole pixels' = {
        & "$root\render-svg.ps1" -Path "$svg\triangle.svg" -Sizes 16 -Out "$out\a.png" | Out-Null
        $png = [Drawing.Bitmap]::new("$out\a.png"); $mixed = 0; $colours = @{}
        for ($by = 0; $by -lt 16; $by++) { for ($bx = 0; $bx -lt 16; $bx++) {
            $a = $png.GetPixel(10 + $bx * 6, 28 + $by * 6).ToArgb(); $colours[$a] = 1
            if ($a -ne $png.GetPixel(15 + $bx * 6, 33 + $by * 6).ToArgb()) { $mixed++ }
        } }
        $png.Dispose(); Same $mixed 0; if ($colours.Count -lt 5) { throw 'the art was not drawn' }
    }
    'render: references come first, on a tint' = {
        & "$root\render-svg.ps1" -Path "$svg\circle.svg" -Compare "$svg\square.svg" -Sizes 96 -Out "$out\a.png" | Out-Null
        $png = [Drawing.Bitmap]::new("$out\a.png")
        $ref = $png.GetPixel(4, 34).Name; $art1 = $png.GetPixel(58, 26 + 76).Name; $art2 = $png.GetPixel(58, $png.Height - 75).Name; $new = $png.GetPixel(4, $png.Height - 8).Name
        $png.Dispose(); Same "$ref $art1 $art2 $new" 'fff4ecd2 ff43a047 ff1e88e5 ffffffff'
    }
    'render: silhouettes are one flat colour' = {
        & "$root\render-svg.ps1" -Path "$svg\circle.svg" -Sizes 96 -Silhouette -Out "$out\a.png" | Out-Null
        & "$root\render-svg.ps1" -Path "$svg\circle.svg" -Sizes 96 -Silhouette -Background '#102030' -Out "$out\b.png" | Out-Null
        $a = [Drawing.Bitmap]::new("$out\a.png"); $b = [Drawing.Bitmap]::new("$out\b.png")
        $got = $a.GetPixel(58, 76).Name, $b.GetPixel(58, 76).Name -join ' '; $a.Dispose(); $b.Dispose()
        Same $got 'ff000000 ffffffff'
    }
    'render: big batches split into readable pages' = {
        1..60 | ForEach-Object { Copy-Item "$svg\plus.svg" "$out\icon-$_.svg" }
        $o = & "$root\render-svg.ps1" -Path "$out\icon-*.svg" -Out "$out\a.png"
        $sum = 0
        foreach ($line in $o) { if ($line -notmatch '\((\d+) x (\d+) px, (\d+) of 60') { throw "unexpected: $line" }; $sum += [int]$Matches[3]; if ([int]$Matches[1] -gt 1560 -or [int]$Matches[2] -gt 1560) { throw "too large: $line" } }
        Same $sum 60; Same (@(Get-ChildItem "$out\a*.png").Count) (@($o).Count)
    }
    'render: a file that cannot be drawn is named' = {
        $o = pwsh -NoProfile -File "$root\render-svg.ps1" -Path "$svg\broken.svg" -Out "$out\a.png" | Out-String
        Same $LASTEXITCODE 1; Has $o '*COULD NOT DRAW broken*'
    }
    'png without a browser' = {
        & $node "$root\render-resvg.mjs" $out '16,48' "$svg\circle.svg" | Out-Null
        Same (@(Get-ChildItem "$out\circle-16.png", "$out\circle-48.png").Count) 2
    }
    'geometry: bounds, silhouette and outline' = {
        $b = & $node "$root\svg-geom.mjs" bounds "$svg\clipped.svg" | Out-String; Same $LASTEXITCODE 1; Has $b '*past the edge*'
        & $node "$root\svg-geom.mjs" bounds "$svg\plus.svg" | Out-Null; Same $LASTEXITCODE 0
        & $node "$root\svg-geom.mjs" silhouette "$svg\clipped.svg" "$out\s.svg" | Out-Null
        Same ([regex]::Matches([IO.File]::ReadAllText("$out\s.svg"), '<path').Count) 1
        & $node "$root\svg-geom.mjs" outline "$svg\plus.svg" "$out\o.svg" --width 1.5 | Out-Null
        $o = [IO.File]::ReadAllText("$out\o.svg"); Same ([regex]::Matches($o, '<path').Count) 2; Has $o '*stroke-width="3"*'
    }
    'geometry agrees with the picture about clipping' = {
        $names = 'circle', 'square', 'triangle', 'plus', 'clipped', 'edge', 'overhang', 'dots'
        $seen = foreach ($r in Check @names) { @($r.issues | Where-Object { $_.level -eq 'error' -and $_.text -match 'outside|runs past' }).Count -gt 0 }
        $exact = foreach ($n in $names) { & $node "$root\svg-geom.mjs" bounds "$svg\$n.svg" | Out-Null; $LASTEXITCODE -ne 0 }
        Same ($seen -join ' ') ($exact -join ' ')
    }
    'minify: smaller, same box' = {
        foreach ($n in 'plus', 'glow') {
            & $node "$root\svg-minify.mjs" "$svg\$n.svg" "$out\$n.svg" | Out-Null; Same $LASTEXITCODE 0
            Has ([IO.File]::ReadAllText("$out\$n.svg")) '*viewBox="0 0 *'
            if ((Get-Item "$out\$n.svg").Length -gt (Get-Item "$svg\$n.svg").Length) { throw "$n grew" }
        }
    }
    'minify: hidden parts, ids, classes and roles survive' = {
        & $node "$root\svg-minify.mjs" "$svg\hidden.svg" "$out\h.svg" | Out-Null
        $h = [IO.File]::ReadAllText("$out\h.svg")
        foreach ($part in 'id="spark"', 'twinkle on', 'id="lid"', 'data-part="lid"', 'id="slot"', 'role="img"', '<title>Eye</title>') { Has $h "*$part*" }
        if ($h.Length -ge (Get-Item "$svg\hidden.svg").Length) { throw 'nothing was saved' }
    }
    'minify: a change you could see is refused' = {
        $o = & $node "$root\svg-minify.mjs" "$svg\fine-detail.svg" "$out\f.svg" --precision 0 | Out-String
        Has $o '*rejected*'; Same ([IO.File]::ReadAllText("$out\f.svg")) ([IO.File]::ReadAllText("$svg\fine-detail.svg"))
    }
    'docs: every command runs as written' = {
        $skill = Join-Path (Split-Path $root) 'skills\svg-craft'
        $lines = foreach ($doc in 'SKILL.md', 'reference.md') {
            foreach ($block in [regex]::Matches([IO.File]::ReadAllText("$skill\$doc"), '(?s)```powershell\r?\n(.*?)```')) { $block.Groups[1].Value -split '\r?\n' | Where-Object { $_ } }
        }
        if (@($lines | Where-Object { $_.StartsWith('&') }).Count -lt 8) { throw 'the commands were not found in the docs' }
        $code = ($lines -join "`n").Replace('$HOME\.claude\svg-tools', $root).Replace('<new.svg>', "'$svg\plus.svg'").Replace('<new2.svg>', "'$svg\circle.svg'").Replace('<old.svg>', "'$svg\square.svg'").Replace('<scratch>', $out)
        if ($code -match '<\w') { throw "unknown placeholder: $($Matches[0])" }
        $code = "`$ErrorActionPreference = 'Stop'`n" + ($code -replace '(?m)^(&.*)$', '$1; if ($LASTEXITCODE) { throw "exit code $LASTEXITCODE" }')
        [IO.File]::WriteAllText("$out\docs.ps1", $code)
        $o = pwsh -NoProfile -File "$out\docs.ps1" 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) { throw $o }
        foreach ($f in 'sheet.png', 'compare.png', 'outline.png', 'min.svg', 'outlined.svg', 'silhouette.svg') { if (-not (Test-Path "$out\$f")) { throw "$f was not written" } }
    }
    'docs: no personal folder in any file' = {
        $files = @(Get-ChildItem -LiteralPath $root -File | Where-Object Extension -In '.ps1', '.mjs', '.md', '.json') + @(Get-ChildItem -LiteralPath (Join-Path (Split-Path $root) 'skills\svg-craft') -File)
        $bad = @($files | Where-Object { [IO.File]::ReadAllText($_.FullName) -match '[A-Za-z]:[\\/]Users[\\/]\w' })
        if ($bad.Count) { throw ($bad.Name -join ', ') }
    }
}

$helpers = @'
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing.Common
function Same($got, $want) { if ("$got" -cne "$want") { throw "got '$got', expected '$want'" } }
function Has($values, $pattern) { if (-not (@($values) -like $pattern)) { throw "nothing like '$pattern' in: $(@($values) -join ' | ')" } }
function Throws($action, $pattern) { try { & $action | Out-Null } catch { Has $_.Exception.Message $pattern; return }; throw "expected an error like '$pattern'" }
function Check { @((& "$root\check-svg.ps1" -Path @($args | ForEach-Object { $_ } | ForEach-Object { "$svg\$_.svg" }) -Json) -join "`n" | ConvertFrom-Json) }
'@

try {
    $list = @(foreach ($name in $checks.Keys) { [pscustomobject]@{ Name = $name; Code = "$helpers`n$($checks[$name])"; Out = Join-Path $tmp "check-$(([array]$checks.Keys).IndexOf($name))" } })
    $done = @($list | ForEach-Object -ThrottleLimit 6 -Parallel {
        $root = $using:root; $svg = $using:svgDir; $out = $_.Out
        $node = Join-Path $root 'node-v26.13.0-win-x64\node.exe'
        New-Item -ItemType Directory -Path $out | Out-Null
        try { $null = . ([scriptblock]::Create($_.Code)); $problem = '' } catch { $problem = "$($_.Exception.Message)".Trim() }
        [pscustomobject]@{ Name = $_.Name; Problem = $problem }
    })
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
foreach ($item in $list) {
    $r = $done | Where-Object Name -EQ $item.Name
    if (-not $r) { $r = @{ Problem = 'the check did not finish' } }
    if ($r.Problem) {
        $reason = (($r.Problem -split '\r?\n' | Select-Object -First 4) -join ' ')
        "FAIL  $($item.Name)"; "      $reason"
        if ($env:GITHUB_ACTIONS) { "::error title=$($item.Name -replace '[:,]', ' ')::$($reason.Replace('%', '%25'))" }   # shown on the run's page without signing in
    } else { "ok    $($item.Name)" }
}
$failed = @($done | Where-Object Problem).Count
"$($list.Count - $failed) of $($list.Count) checks passed"
if ($failed -gt 0 -or $done.Count -ne $list.Count) { exit 1 }
