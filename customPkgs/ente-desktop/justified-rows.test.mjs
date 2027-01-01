// node --experimental-strip-types justified-rows.test.mjs (run when the
// package is built).
import assert from "node:assert/strict";
import {
  clampRatio,
  clampZoom,
  justifiedRows,
  photoCentres,
} from "./justified-rows.ts";

const widths = (row) => row.columns.split(" ").map(parseFloat);
const total = (row, gap) =>
  widths(row).reduce((a, x) => a + x, 0) + (widths(row).length - 1) * gap;
let seed = 3;
const next = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
const shapes = [3 / 2, 2 / 3, 4 / 3, 3 / 4, 16 / 9, 9 / 16, 1];

for (let run = 0; run < 400; run++) {
  const width = 500 + Math.floor(next() * 2500);
  const gap = 4;
  const lists = Array.from({ length: 1 + Math.floor(next() * 12) }, () =>
    Array.from({ length: 1 + Math.floor(next() ** 3 * 60) }, () =>
      clampRatio(
        next() < 0.05 ? next() * 9 : shapes[Math.floor(next() * shapes.length)],
      ),
    ),
  );
  const rows = justifiedRows(lists, width, gap);
  const target = width >= 720 ? 200 : 120;
  // Every photo once, in order; each list's date once, before its photos.
  const seen = rows.flatMap((r) =>
    r.groups.flatMap((g) =>
      Array.from(
        { length: g.end - g.start },
        (_, i) => `${g.list}:${g.start + i}`,
      ),
    ),
  );
  assert.deepEqual(
    seen,
    lists.flatMap((l, i) => l.map((_, j) => `${i}:${j}`)),
  );
  for (const r of rows) {
    assert.equal(r.first, r.groups[0].start == 0);
    assert.ok(
      total(r, gap) <= width + 0.5,
      `too wide: ${total(r, gap)} in ${width}`,
    );
    // Columns: a photo each, and one between two days.
    const photos = r.groups.reduce((a, g) => a + g.end - g.start, 0);
    assert.equal(widths(r).length, photos + r.groups.length - 1);
    assert.equal(r.dateColumns.split(" ").length, 2 * r.groups.length - 1);
    // Near the usual height, but for a lone very wide photo.
    if (photos > 1)
      assert.ok(
        r.height > target * 0.55 && r.height < target * 1.8,
        `height ${r.height} for ${target}`,
      );
    // In their own proportions.
    if (r.groups.length == 1) {
      const g = r.groups[0];
      widths(r).forEach((w, i) =>
        assert.ok(Math.abs(w / r.height - lists[g.list][g.start + i]) < 0.01),
      );
      // Full, but for the last of its list.
      if (g.end < lists[g.list].length)
        assert.ok(Math.abs(total(r, gap) - width) < 0.5);
    }
  }
}
// Days side by side: the dates start where their photos do.
const [row] = justifiedRows([[0.5], [1.5, 1.5]], 1400, 4);
assert.equal(
  widths(row)[0] + widths(row)[1],
  parseFloat(row.dateColumns.split(" ")[0]) + 44,
);
assert.deepEqual(
  [undefined, 0, NaN, Infinity, 20, 0.1, 1.5].map(clampRatio),
  [1, 1, 1, 1, 3.5, 0.5, 1.5],
);
assert.deepEqual(justifiedRows([], 1000, 4), []);
// Where the photos are: what the grid does with these columns.
assert.deepEqual(photoCentres("100px 50px", [2], 4), [50, 129]);
assert.deepEqual(
  photoCentres("100px 44px 60px 20px", [1, 2], 4),
  [50, 182, 226],
);
for (const r of justifiedRows([[1, 1.5], [0.7], [1.5, 1, 1]], 2200, 4)) {
  const counts = r.groups.map((g) => g.end - g.start);
  assert.equal(
    photoCentres(r.columns, counts, 4).length,
    counts.reduce((a, x) => a + x, 0),
  );
}
// Another height: larger photos, fewer to a row.
const many = [Array.from({ length: 200 }, (_, i) => shapes[i % shapes.length])];
assert.ok(
  justifiedRows(many, 1600, 4, 400).length >
    1.6 * justifiedRows(many, 1600, 4, 200).length,
);
assert.deepEqual([1, 9, 0.01, NaN, 0].map(clampZoom), [1, 2.4, 0.4, 1, 1]);
console.log("justified rows: ok");
