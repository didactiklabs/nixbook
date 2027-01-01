import assert from "node:assert/strict";
import { faceAt, facePlaces } from "./face-places.ts";

const near = (a, b) =>
  Object.keys(b).forEach((k) => assert.ok(Math.abs(a[k] - b[k]) < 1e-6, k));
const looked = { width: 4000, height: 3000 };
const shown = { x: 100, y: 50, width: 800, height: 600 };
const face = { x: 0.5, y: 0.5, width: 0.1, height: 0.1 };

// Its place, with a little around it, on a smaller version too
for (const natural of [looked, { width: 720, height: 540 }])
  near(facePlaces([face], looked, natural, shown)[0], {
    x: 100 + 0.488 * 800,
    y: 50 + 0.488 * 600,
    width: 0.124 * 800,
    height: 0.124 * 600,
  });
// Never out of the photo
near(
  facePlaces(
    [{ x: -0.02, y: 0.95, width: 0.1, height: 0.1 }],
    looked,
    looked,
    shown,
  )[0],
  { x: 100, y: 50 + 0.938 * 600, width: 0.092 * 800, height: 0.062 * 600 },
);
// Turned or cropped since; not loaded yet
for (const natural of [
  { width: 3000, height: 4000 },
  { width: 3000, height: 3000 },
  { width: 0, height: 0 },
])
  assert.deepEqual(facePlaces([face], looked, natural, shown), []);
assert.equal(
  facePlaces([face], looked, { width: 720, height: 541 }, shown).length,
  1,
);

const places = [
  { x: 0, y: 0, width: 100, height: 100 },
  { x: 40, y: 40, width: 20, height: 20 },
];
assert.equal(faceAt(places, 10, 10), 0);
assert.equal(faceAt(places, 50, 50), 1);
assert.equal(faceAt(places, 200, 50), -1);
assert.equal(faceAt([], 0, 0), -1);
console.log("face places: ok");
