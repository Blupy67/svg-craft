// svg-minify.mjs - shrinks an SVG with svgo: rounds numbers to fewer decimals and drops redundant markup.
//   node svg-minify.mjs <in.svg> <out.svg> [--precision auto|2|3|4] [--tolerance 4]
// Every setting is tried, and the smallest result that passes both checks is written:
//   structure  every id, class, animation, style, script, title and data-* attribute is still there, because
//              code or CSS may use it even when it changes no pixels (a hidden sparkle, a blinking eye)
//   pixels     the original and the result look the same when drawn 512 px wide
// If nothing smaller passes, the original is copied unchanged.
import fs from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { Resvg } = require('@resvg/resvg-js');
const { optimize } = await import('svgo');

const args = process.argv.slice(2);
const flagValue = (name, fallback) => {
    const i = args.indexOf(name);
    return i >= 0 && args[i + 1] !== undefined ? args[i + 1] : fallback;
};
const [inFile, outFile] = args.filter((a, i) => !a.startsWith('--') && !['--precision', '--tolerance'].includes(args[i - 1]));
if (!inFile || !outFile) {
    console.error('usage: node svg-minify.mjs <in.svg> <out.svg> [--precision auto|2|3|4] [--tolerance 4]');
    process.exit(2);
}
const precisionArg = flagValue('--precision', 'auto');
const precisions = precisionArg === 'auto' ? [2, 3, 4] : [Number(precisionArg)];
const tolerance = Number(flagValue('--tolerance', 4));
const MAX_SHARE = 0.0005;   // at most 0.05% of pixels may differ by more than the tolerance
const MAX_WORST = 96;       // and no single pixel by more than this (0-255), so a small detail cannot vanish

const original = fs.readFileSync(inFile, 'utf8');

function minify(svg, precision, mergePaths) {
    return optimize(svg, {
        multipass: true,
        floatPrecision: precision,
        plugins: [{
            name: 'preset-default',
            params: { overrides: {
                mergePaths,                    // can change how overlapping shapes fill, so the pixel check decides
                convertTransform: false,       // moves glow edges
                cleanupIds: false,             // the rest remove or rename things that code and CSS may refer to
                removeHiddenElems: false,
                removeEmptyContainers: false,
                inlineStyles: false,
                minifyStyles: false,
                removeUnknownsAndDefaults: { keepRoleAttr: true },
            } },
        }],
    }).data.trimEnd() + '\n';
}

// counts everything that code, CSS or a screen reader can refer to
function structure(svg) {
    const found = new Map();
    const add = key => found.set(key, (found.get(key) ?? 0) + 1);
    for (const [, tag, attributes] of svg.replace(/<!--[\s\S]*?-->/g, '').matchAll(/<([A-Za-z][\w:.-]*)((?:[^>"']|"[^"]*"|'[^']*')*)>/g)) {
        if (/^(animate\w*|set|style|script|title|use|image|text|foreignObject)$/.test(tag)) add('<' + tag + '>');
        for (const [, name, double, single] of attributes.matchAll(/([\w:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')/g)) {
            const value = double ?? single;
            if (name === 'id') add('id "' + value + '"');
            else if (name === 'class') value.split(/\s+/).filter(Boolean).forEach(c => add('class "' + c + '"'));
            else if (name.startsWith('data-') || name.startsWith('aria-') || name === 'role' || /^on[a-z]+$/.test(name)) add(name);
        }
    }
    return found;
}
const wanted = structure(original);
function lostParts(svg) {
    const now = structure(svg);
    return [...wanted].filter(([key, count]) => (now.get(key) ?? 0) < count).map(([key]) => key);
}

function render(svg) {
    if (!/<svg\b[^>]*\sxmlns\s*=/.test(svg)) svg = svg.replace(/<svg\b/, '<svg xmlns="http://www.w3.org/2000/svg"');
    const img = new Resvg(svg, { fitTo: { mode: 'width', value: 512 } }).render();
    return { width: img.width, height: img.height, data: img.pixels };
}

function pixelCheck(a, b) {
    if (a.width !== b.width || a.height !== b.height) return { passed: false, text: 'the two renders differ in size' };
    let worst = 0, differing = 0;
    for (let i = 0; i < a.data.length; i += 4) {
        let d = 0;
        for (let k = 0; k < 4; k++) d = Math.max(d, Math.abs(a.data[i + k] - b.data[i + k]));
        if (d > worst) worst = d;
        if (d > tolerance) differing++;
    }
    const share = differing / (a.width * a.height);
    return { passed: share <= MAX_SHARE && worst <= MAX_WORST, text: `worst difference ${worst}/255, ${(share * 100).toFixed(3)}% of pixels over ${tolerance}` };
}

const reference = render(original);
const visible = reference.data.some(v => v > 0);
let chosen = { label: 'the original, unchanged', svg: original };
if (!visible) {
    console.log('resvg draws nothing for this file, so a change could not be checked');
} else {
    for (const mergePaths of [true, false]) {
        for (const precision of precisions) {
            const svg = minify(original, precision, mergePaths);
            const lost = lostParts(svg);
            const check = lost.length ? { passed: false, text: 'lost ' + lost.join(', ') } : pixelCheck(reference, render(svg));
            const label = `precision ${precision}, mergePaths ${mergePaths}`;
            console.log(`${label}: ${Buffer.byteLength(svg)} bytes, ${check.text} -> ${check.passed ? 'accepted' : 'rejected'}`);
            if (check.passed && Buffer.byteLength(svg) < Buffer.byteLength(chosen.svg)) chosen = { label, svg };
        }
    }
}
fs.writeFileSync(outFile, chosen.svg);
const before = Buffer.byteLength(original), after = Buffer.byteLength(chosen.svg);
console.log(`wrote ${outFile} using ${chosen.label}: ${before} -> ${after} bytes (${Math.round(100 * (1 - after / before))}% smaller)`);
