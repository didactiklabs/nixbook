import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";

const source = readFileSync(new URL("./crop-tools.js", import.meta.url));
const { borders, together } = vm.runInThisContext(`${source}; cropTools`);

const W = 200;
const H = 300;
const page = (paper, draw) => {
  const grey = new Uint8Array(W * H).fill(paper);
  draw?.((x0, y0, x1, y1, level) => {
    for (let y = y0; y < y1; y++) grey.fill(level, y * W + x0, y * W + x1);
  });
  return borders(grey, W, H);
};
const near = (cut, want) =>
  Object.entries(want).forEach(([side, share]) =>
    assert.ok(Math.abs(cut[side] - share) < 0.011, `${side} ${cut[side]}`),
  );
const none = { top: 0, right: 0, bottom: 0, left: 0 };

// White borders, and black ones
for (const [paper, ink] of [
  [255, 0],
  [8, 200],
])
  near(
    page(paper, (fill) => fill(20, 24, 170, 282, ink)),
    { left: 0.1, right: 0.15, top: 0.08, bottom: 0.06 },
  );
// Drawn to the edges, or to a corner: nothing cut
assert.deepEqual(
  page(255, (fill) => fill(0, 0, W, H, 90)),
  page(90),
);
assert.deepEqual(
  page(255, (fill) => fill(0, 0, 60, 60, 0)),
  none,
);
// An almost empty page isn't blown up
const sparse = page(255, (fill) => fill(95, 145, 105, 155, 0));
assert.ok(Object.values(sparse).every((share) => share < 0.18));
// Dust isn't the drawing; a thin border isn't worth it
near(
  page(255, (fill) => {
    fill(40, 30, 160, 270, 0);
    fill(5, 100, 6, 101, 0);
  }),
  { left: 0.2 - 0.02, top: 0.1 },
);
assert.equal(page(255, (fill) => fill(3, 30, 160, 270, 0)).left, 0);

const cut = (top, bottom, left, right) => ({ top, bottom, left, right });
assert.deepEqual(
  together([
    { cut: cut(0.1, 0.1, 0.1, 0.1), room: 1 },
    { cut: cut(0.05, 0.15, 0.1, 0.1), room: 1 },
  ]),
  { top: 0.05, bottom: 0.1, scale: 1 / 0.85 },
);
// A page as wide as its place can't grow past it
assert.equal(together([{ cut: cut(0.1, 0.1, 0, 0), room: 1 }]).scale, 1);
console.log("crop: ok");
