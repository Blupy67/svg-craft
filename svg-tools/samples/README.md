# samples

This folder is empty on purpose. Nothing in svg-craft needs it.

If you want Claude to match a style that is not part of your project, put those SVGs here, or in a subfolder, and ask Claude to compare against them:

```powershell
$t = "$HOME\.claude\svg-tools"
& "$t\render-svg.ps1" -Path new-icon.svg -Compare "$t\samples\my-art\*.svg" -Sizes 24,96 -Out sheet.png
```
