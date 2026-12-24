# svg-craft

**Give Claude Code a way to see the SVG it draws.** Claude writes SVG as text, so it cannot see the result. svg-craft makes it look: it draws, renders a sheet at real pixel sizes, reads the picture, and fixes what it sees.

## What you get

- **A drawing process** (`skills/svg-craft/SKILL.md`): a short brief, three different concepts, big shapes before details, and rules for art that reads when small, looks joined together and looks natural. It also covers feedback, so "start from scratch" gives a new design instead of the old one with another prop.
- **Readable sheets**: small sizes are enlarged with hard pixels, so Claude can judge a 16 px icon. Existing art or the previous version can sit beside the new one.
- **A checker** for clipped shapes and stray specks.
- **A minifier** that accepts only a result that looks the same and keeps every id, class and hidden part your code may use.
- **Exact shape tools**: bounds, merged silhouettes, and one outline around overlapping parts.
- **A self-test** that also runs every command in the skill as written.

## Requirements

- Windows 10 or 11
- PowerShell 7 or later: `winget install --id Microsoft.PowerShell --exact`
- Google Chrome or Microsoft Edge
- An internet connection for setup
- [Claude Code](https://claude.com/claude-code)

No admin rights are needed, and setup does not change PATH.

## Install

```powershell
git clone https://github.com/Blupy67/svg-craft.git
cd svg-craft
pwsh -File .\setup.ps1
pwsh -File "$HOME\.claude\svg-tools\selftest.ps1"
```

No Git? Download the ZIP from the repository page, extract it, and run the last two commands in that folder.

Setup copies the skill to `~\.claude\skills\svg-craft` and the tools to `~\.claude\svg-tools`. It downloads a portable Node.js 26.13.0, checks it against the SHA-256 checksums nodejs.org publishes, and installs the exact npm packages from `package-lock.json` with install scripts turned off. Run it again to update. `-Target <folder>` installs somewhere else.

When the self-test passes, start a new Claude Code session. Claude uses the skill when you ask for SVG art, and you can call it with `/svg-craft`.

## Try it

> Draw a watering can icon. It will be shown at 24 px on a dark green background. Show me three different designs first.

It helps to tell Claude the smallest size, the background, and what you like about an earlier version.

## Limits

- Windows only.
- The minifier checks its result with resvg, which draws glows a little differently from Chrome.
- `svg-geom` does not measure filters, masks, `use`, text or images. The checker sees all of them.

## Troubleshooting

- **"setup.ps1 is not digitally signed"**: Windows marks files from a downloaded ZIP. Run `Unblock-File .\setup.ps1`, then run setup again.
- **"No Chrome or Edge found"**: install one of them, or pass `-Browser <path to the exe>`.
- **"This script requires PowerShell 7"**: run the command with `pwsh`, not `powershell`.
- **Setup cannot reach nodejs.org or the npm registry**: check your connection or proxy, then run setup again.

## Uninstall

```powershell
Remove-Item -Recurse "$HOME\.claude\skills\svg-craft", "$HOME\.claude\svg-tools"
```

## Licence

MIT. See [LICENSE](LICENSE). Third-party libraries keep their own licences, listed in `svg-tools/LIBRARIES.md`. Node.js is installed from nodejs.org under its own licence.
