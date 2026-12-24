# SVG reference

Traps that render wrong without an error, then the exact-shape tool and the options of the other tools.

## Traps

**Files and pages**
- Ids are shared by the whole page. Two inline SVGs that both use `id="g"` end up with the first one's gradient or clip, so prefix ids per drawing (`leaf-shine`).
- An SVG used as a file or in `<img>` needs `xmlns="http://www.w3.org/2000/svg"`. It cannot see the page's CSS, fonts or text colour, so `currentColor` turns black there.
- `<title>` as the first child names the image for screen readers. A decorative inline icon takes `aria-hidden="true"` instead.
- Text changes shape with the installed fonts. Convert it to paths for icons and logos.

**Filters and gradients**
- A filter only paints in the shape's box plus 10% per side, so a glow is cut off square. Set the region: `x="-50%" y="-50%" width="200%" height="200%"`, or more for a big blur.
- A straight horizontal or vertical line has a box with no height or width, so a gradient or filter on it draws nothing. Use `gradientUnits="userSpaceOnUse"`, or a thin rectangle.
- Fade a glow to `stop-opacity="0"` of the same colour. Fading to another transparent colour leaves a dirty edge.

**Shapes and strokes**
- A stroke sits half outside its path, and round caps add another half width at each end. Count both when keeping art inside the box.
- Open paths are still filled. A curve meant as a line needs `fill="none"`.
- Two shapes that share an edge show a hairline between them. Let one run under the other.
- Opacity on each of several overlapping shapes darkens the overlaps. Put the opacity on their group.
- `fill-rule="evenodd"` cuts holes where subpaths overlap.
- Arc: `A rx ry rotation large-arc sweep x y`. `sweep` 1 goes clockwise on screen, because y points down.

**Transforms**
- They apply right to left: `translate(12 12) rotate(30)` rotates around the origin, then moves.
- CSS animations rotate around the drawing's top-left corner. Add `transform-box: fill-box; transform-origin: center`.

**Clip and mask**
- `clipPath` cuts a hard edge and ignores strokes. `mask` fades: white shows, black hides.

**Pixel grid**
- Edges look sharp when they land on whole pixels. In a 24-unit box that is every whole unit at 24 px, and every 1.5 units at 16 px.

## Outlines around overlapping parts

One outline around several shapes, without inner seams: draw them all first with a thick stroke in the outline colour and `stroke-linejoin="round"`, then draw them again on top without it. Or let the tool do it:

```powershell
$t = "$HOME\.claude\svg-tools"; $node = "$t\node-v26.13.0-win-x64\node.exe"
& $node "$t\svg-geom.mjs" outline <new.svg> <scratch>\outlined.svg --width 1.2 --color '#1d2a1f'
& $node "$t\svg-geom.mjs" silhouette <new.svg> <scratch>\silhouette.svg
& $node "$t\svg-geom.mjs" bounds <new.svg>
```

`svg-geom` works from the coordinates. It handles shapes, strokes, clips and transforms, but not filters, masks, `<use>`, `<text>` or `<image>`. `bounds` prints the exact box of every shape and exits 1 if one leaves the viewBox.

## Tool options

- **render-svg** `-Sizes` takes any sizes. `-Compare` takes the previous version, existing project art, or references the user put in `$HOME\.claude\svg-tools\samples\`. `-Background` sets the real background colour. More tiles than fit go to `sheet-2.png`, `sheet-3.png` and so on.
- **check-svg** calls a detached piece a speck when it is under 2% of the box, and mentions it under 5%. `-Speck 0` turns that off for deliberate dust or sparkles, and `-Speck 1.5` sets the size in units. `-Tolerance` is the overhang in units that still passes. `-Json` gives data.
- **svg-minify** `--precision 2|3|4` fixes the number of decimals. By default it tries all three.
