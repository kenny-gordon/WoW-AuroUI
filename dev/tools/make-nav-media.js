// Draws AuroNavigation's textures: white, antialiased (4x4 samples a pixel),
// straight alpha, uncompressed 32-bit BGRA TGA, tinted in game by the
// palette. Shapes are AuroUI's own.
// Usage: node dev/tools/make-nav-media.js
const fs = require("fs");
const path = require("path");

const out = path.join(__dirname, "..", "..", "AuroNavigation", "Media");
fs.mkdirSync(out, { recursive: true });

function tga(name, size, coverage) {
    const header = Buffer.alloc(18);
    header[2] = 2; // uncompressed true colour
    header.writeUInt16LE(size, 12);
    header.writeUInt16LE(size, 14);
    header[16] = 32;
    header[17] = 8 | 0x20; // 8 alpha bits, top-left origin
    const pixels = Buffer.alloc(size * size * 4);
    const samples = 4;
    for (let py = 0; py < size; py++) {
        for (let px = 0; px < size; px++) {
            let hit = 0;
            for (let sy = 0; sy < samples; sy++) {
                for (let sx = 0; sx < samples; sx++) {
                    // Shapes are drawn on a 0-24 grid whatever the size.
                    const x = ((px + (sx + 0.5) / samples) / size) * 24;
                    const y = ((py + (sy + 0.5) / samples) / size) * 24;
                    if (coverage(x, y)) hit++;
                }
            }
            const alpha = Math.round((hit / (samples * samples)) * 255);
            const i = (py * size + px) * 4;
            pixels[i] = 255; pixels[i + 1] = 255; pixels[i + 2] = 255; pixels[i + 3] = alpha;
        }
    }
    fs.writeFileSync(path.join(out, name + ".tga"), Buffer.concat([header, pixels]));
}

function inPolygon(points, x, y) {
    let inside = false;
    for (let i = 0, j = points.length - 1; i < points.length; j = i++) {
        const [xi, yi] = points[i], [xj, yj] = points[j];
        if ((yi > y) !== (yj > y) && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) inside = !inside;
    }
    return inside;
}
const dist = (x, y, cx, cy) => Math.hypot(x - cx, y - cy);

// The pointer: a navigation arrowhead pointing up, centred on the grid.
const ARROW = [[12, 2.5], [19.6, 20.6], [12, 16.6], [4.4, 20.6]];
tga("Arrow", 64, (x, y) => inPolygon(ARROW, x, y + 0.4));
// The broker feed's arrow: the pointer turned in 64 steps, an 8 x 8 sheet of
// 32-pixel cells. Cell i (left to right, then down, from 0) is turned i/64 of
// a full turn counter-clockwise, as the arrow's SetRotation.
(function sheet() {
    const cells = 8, cell = 32, size = cells * cell;
    const header = Buffer.alloc(18);
    header[2] = 2;
    header.writeUInt16LE(size, 12);
    header.writeUInt16LE(size, 14);
    header[16] = 32;
    header[17] = 8 | 0x20;
    const pixels = Buffer.alloc(size * size * 4);
    const samples = 4;
    for (let i = 0; i < cells * cells; i++) {
        const angle = (i / (cells * cells)) * 2 * Math.PI;
        const cos = Math.cos(angle), sin = Math.sin(angle);
        const ox = (i % cells) * cell, oy = Math.floor(i / cells) * cell;
        for (let py = 0; py < cell; py++) {
            for (let px = 0; px < cell; px++) {
                let hit = 0;
                for (let sy = 0; sy < samples; sy++) {
                    for (let sx = 0; sx < samples; sx++) {
                        // Turn the sample back by the cell's angle (screen y
                        // grows down, so counter-clockwise on screen).
                        const x = ((px + (sx + 0.5) / samples) / cell) * 24 - 12;
                        const y = ((py + (sy + 0.5) / samples) / cell) * 24 - 12;
                        const rx = x * cos - y * sin + 12, ry = x * sin + y * cos + 12;
                        if (inPolygon(ARROW, rx, ry + 0.4)) hit++;
                    }
                }
                const j = ((oy + py) * size + ox + px) * 4;
                pixels[j] = 255; pixels[j + 1] = 255; pixels[j + 2] = 255;
                pixels[j + 3] = Math.round((hit / (samples * samples)) * 255);
            }
        }
    }
    fs.writeFileSync(path.join(out, "ArrowSheet.tga"), Buffer.concat([header, pixels]));
})();
// The dial's ring: thin, near the edge.
tga("Ring", 128, (x, y) => { const d = dist(x, y, 12, 12); return d <= 11.6 && d >= 10.6; });
// The dial's face.
tga("Disc", 64, (x, y) => dist(x, y, 12, 12) <= 11.6);
// A map pin: a round head over a point, with a hole.
tga("Pin", 32, (x, y) => {
    const head = dist(x, y, 12, 9) <= 7;
    const point = inPolygon([[5.6, 11], [18.4, 11], [12, 22.5]], x, y);
    return (head || point) && dist(x, y, 12, 9) > 2.6;
});
// Line joints and ends, and the minimap's edge marker.
tga("Dot", 32, (x, y) => dist(x, y, 12, 12) <= 11);
// The route line: solid in the middle half, soft to the edges (a Line
// texture's height is its thickness).
(function line() {
    const size = 32;
    const header = Buffer.alloc(18);
    header[2] = 2;
    header.writeUInt16LE(size, 12);
    header.writeUInt16LE(size, 14);
    header[16] = 32;
    header[17] = 8 | 0x20;
    const pixels = Buffer.alloc(size * size * 4);
    for (let py = 0; py < size; py++) {
        const v = Math.abs((py + 0.5) / size - 0.5) * 2; // 0 middle, 1 edge
        const alpha = v <= 0.5 ? 255 : Math.round(255 * Math.max(0, 1 - (v - 0.5) / 0.5));
        for (let px = 0; px < size; px++) {
            const i = (py * size + px) * 4;
            pixels[i] = 255; pixels[i + 1] = 255; pixels[i + 2] = 255; pixels[i + 3] = alpha;
        }
    }
    fs.writeFileSync(path.join(out, "Line.tga"), Buffer.concat([header, pixels]));
})();
console.log("Wrote AuroNavigation/Media");
