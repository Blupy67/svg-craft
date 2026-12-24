# svg-tools

The tools behind the svg-craft skill. `SKILL.md` shows the everyday commands and `reference.md` explains the options. `Get-Help .\render-svg.ps1 -Full` and `Get-Help .\check-svg.ps1 -Full` print the details.

| File | What it does | Needs |
|---|---|---|
| `render-svg.ps1` | Draws SVGs on a compact PNG sheet, with small sizes enlarged | Chrome or Edge |
| `check-svg.ps1` | Finds clipped shapes and stray specks, and measures how much of the box the art fills | Chrome or Edge |
| `svg-minify.mjs` | Shrinks an SVG, and accepts only a result that looks the same and keeps every id, class and hidden part | Node (bundled) |
| `svg-geom.mjs` | Exact bounds, a merged silhouette, or one outline around overlapping parts | Node (bundled) |
| `render-resvg.mjs` | Plain PNGs without a browser; glows look a little different from Chrome | Node (bundled) |
| `add-lib.ps1` | Adds an npm package: exact version, at least 14 days old, allowed licence, no install scripts | Node (bundled) |
| `selftest.ps1` | Tests all of the above, and runs every command in the skill as written | everything |
| `svg-common.ps1` | Code shared by the two browser tools | |

Setup puts Node in `node-v26.13.0-win-x64\`. It is not on PATH.

`LIBRARIES.md` lists every npm package with its licence. `samples\` is an optional place for your own reference SVGs.

## Calling the scripts

From PowerShell, start with `&` so that lists and variables work:

```powershell
$t = "$HOME\.claude\svg-tools"
& "$t\render-svg.ps1" -Path a.svg, b.svg -Sizes 16,24,96 -Out sheet.png
```

From another shell, use `pwsh -File` and join lists with commas: `-Path a.svg,b.svg`.

Several sessions can use the tools at the same time. Each run has its own temporary folder and browser profile.
