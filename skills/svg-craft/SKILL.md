---
name: svg-craft
description: Draws, redraws and reviews SVG art - icons, sprites, illustrations, logos, and SVG built in code. Use for any SVG drawing, for feedback on one ("make it look more natural", "unreadable when small", "start from scratch"), and for checking or minifying SVG files. Renders real-size sheets to look at, finds clipped shapes and stray specks, and shrinks files safely.
---

# SVG craft

SVG source does not show you the drawing. Judge the art only from a render you have read.

If the project has its own art rules (CLAUDE.md, memory notes, a spec), they win over this file.

## Commands

PowerShell. Set `$t` in every call, because shell variables do not last between calls.

```powershell
$t = "$HOME\.claude\svg-tools"
& "$t\render-svg.ps1" -Path <new.svg>, <new2.svg> -Sizes 16,24,96 -Out <scratch>\sheet.png
& "$t\render-svg.ps1" -Path <new.svg> -Compare <old.svg> -Sizes 24,96 -Out <scratch>\compare.png
& "$t\render-svg.ps1" -Path <new.svg> -Silhouette -Background '#dfe8d0' -Out <scratch>\outline.png
& "$t\check-svg.ps1" -Path <new.svg>, <new2.svg>
& "$t\node-v26.13.0-win-x64\node.exe" "$t\svg-minify.mjs" <new.svg> <scratch>\min.svg
```

- **render-svg** prints the PNG paths it wrote. Read every one. Sizes up to 32 px are shown enlarged with hard pixels, with the real size beside them.
- **check-svg** fails a file for clipped shapes and stray specks, and prints how much of the box the art fills.
- **svg-minify** keeps every id, class and hidden part, and only accepts a result that draws the same.
- In Bash, use `pwsh -File <script> -Path a.svg,b.svg` with literal paths.
- If the tools folder is missing, ask the user to run `setup.ps1` from the svg-craft repository.

Work in a scratch folder. Files enter the project only at step 6.

## 1. Brief

Write these four lines before drawing:

- **Subject:** what the thing is or does, in its most recognisable form. An emoji or placeholder that happens to sit there now is not the subject.
- **Smallest size** it will be shown at, and the background behind it. Look both up in the project.
- **Keep:** what the user said they like. It carries over unchanged. Everything else is open.
- **Neighbours:** the art it will sit beside. If the set already has a drawing of the same thing, reuse that drawing.

## 2. Concepts

For new, reimagined or restarted art, draw three concepts as flat shapes and render them with `-Silhouette` at the smallest size. Concepts must differ in **composition**: what the main mass is, where it stands, which way it grows. The same composition with another prop or colour is the same concept.

Show the user the options when the request is open or a round was already rejected. Otherwise take the strongest and go on.

*Done when* the chosen outline alone names the subject, and does not look like something else. A ball with short spikes, for example, reads as a virus.

## 3. Draw

List the parts back to front with a rough box for each. Draw repeated things (leaves, petals, rays, crystals) with a small function and tune its numbers. Big shapes come first, then details.

- **Readable small.** Few, large parts. At the smallest size every line and gap needs at least one real pixel, which is `box units / pixel size` (1.5 units for a 24-unit box at 16 px). Use filled shapes over thin lines, and make touching colours differ in lightness, not only in hue.
- **Joined.** Each part grows out of another: its end sits inside what it joins, usually drawn behind it, with a visible joint such as a collar, cap, socket or thickening. Give each attachment its own spot.
- **Natural means irregular but organised.** One growth direction, sizes shrinking toward the tip, and every copy with its own lean, width and off-centre point. Identical copies look stamped, and random angles look like a pile.
- **Room.** Parts either overlap clearly or stand clearly apart; nearly touching reads as a mistake. Keep the space behind the main part plain, and give small extras one zone of their own.
- **One focal point** with the most size and contrast. Power comes from mass, a bold outline and one strong light or effect. More props only add clutter.
- **Light and line.** One light direction, three tones per material (base, shade, highlight), and one outline width in a very dark version of the fill colour.
- **Part of a set.** Match the neighbours' outline width, light, margins and fill percentage, but give each piece its own outline and layout.

Read `$HOME\.claude\skills\svg-craft\reference.md` before using a filter, gradient, clip, mask, arc or transform, before inlining several SVGs in one page, or when you need exact shapes: a merged silhouette, an outline around overlapping parts, or precise bounds.

## 4. Look and fix

Render, read the PNG, and write each fault as *where, what is wrong, what it should look like*. Then fix and render again. Look in this order: smallest size, wrong lookalike, joints, crowding, neighbours, details.

*Done when* check-svg passes, you have read a render of this exact version at its smallest size, and you can find no fault to write down.

## 5. Feedback

Keep every version the user has seen (`name-v1.svg`, `name-v2.svg`). They may want an earlier one back.

- **Turn the comment into something visible, with a direction.** "The curve is too strong" means a lower arch. After the change, render with `-Compare` against the previous version, and confirm it moved that way and the Keep parts did not change.
- **Match the size of the request.** *Tweak*: adjust that part, including adding to it. *Redraw*: new paths for that part. *Reimagine, from scratch, scrap it*: back to step 2 for a new composition, without looking at the old source. Only the Keep line survives.
- **When two readings give different drawings, ask.** "Connect it to the tree" could mean the trunk or the branch.
- **A reference image** sets the shape. Match its outline closely.

## 6. Deliver

Minify, run check-svg on the result, put it in the project, and look at it in place at its real size. Watch for cut-off edges, badges covering it, and colours that sink into the real background.
