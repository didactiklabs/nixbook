// node --experimental-strip-types undo-trash.test.mjs (run when the package
// is built).
import assert from "node:assert/strict";
import { restorePlan, together, undoTrash } from "./undo-trash.ts";

const album = (id, type = "album", owner = 1) => ({
  id,
  type,
  owner: { id: owner },
});
const file = (id) => ({ id });
const albums = [
  album(10),
  album(11),
  album(12, "favorites"),
  album(13, "uncategorized"),
  album(20, "album", 2),
];
const trashed = (of) => ({
  files: Object.keys(of).map((id) => file(+id)),
  albumsOf: new Map(Object.entries(of).map(([id, a]) => [+id, a])),
});

// A server: what it holds after the trash, and what each call does to it.
const server = (fail = () => false) => {
  const inAlbum = new Map();
  const inTrash = new Set();
  const put = (a, files) =>
    files.forEach((f) =>
      inAlbum.set(f.id, [...(inAlbum.get(f.id) ?? []), a.id]),
    );
  return {
    inAlbum,
    inTrash,
    restoreTo: async (a, files) => {
      if (fail("restore", a.id)) throw new Error("no");
      assert.equal(a.owner.id, 1, "restored into an album of the user's");
      files.forEach((f) => {
        assert.ok(inTrash.delete(f.id), "restored once, from the trash");
      });
      put(a, files);
    },
    addTo: async (a, files) => {
      if (fail("add", a.id)) throw new Error("no");
      files.forEach((f) =>
        assert.ok(!inTrash.has(f.id), "added once out of the trash"),
      );
      put(a, files);
    },
  };
};
const run = async (of, fail) => {
  const t = trashed(of);
  const s = server(fail);
  t.files.forEach((f) => s.inTrash.add(f.id));
  const result = await undoTrash(
    restorePlan(t, albums, 1),
    s.restoreTo,
    s.addTo,
  );
  return {
    result,
    where: Object.fromEntries(
      [...s.inAlbum].map(([id, a]) => [id, a.sort((x, y) => x - y)]),
    ),
    trash: [...s.inTrash],
  };
};

// Back in every album, a friend's too.
assert.deepEqual(
  await run({ 1: [10], 2: [10, 11, 12], 3: [20, 11], 4: [13] }),
  {
    result: { restored: 4, left: 0, albumMissed: false },
    where: { 1: [10], 2: [10, 11, 12], 3: [11, 20], 4: [13] },
    trash: [],
  },
);
// Only a favourite; in a list twice; an album deleted meanwhile.
assert.deepEqual((await run({ 1: [12], 2: [11, 11], 3: [99, 10] })).where, {
  1: [12],
  2: [11],
  3: [10],
});
// Nowhere of the user's to go: left in the trash, and said.
assert.deepEqual(await run({ 1: [20], 2: [99], 3: [] }), {
  result: { restored: 0, left: 3, albumMissed: false },
  where: {},
  trash: [1, 2, 3],
});
// One step failing keeps nothing else from going back.
assert.deepEqual(
  await run(
    { 1: [10, 11], 2: [11, 12] },
    (what, id) => what == "restore" && id == 10,
  ),
  {
    result: { restored: 1, left: 1, albumMissed: false },
    where: { 2: [11, 12] },
    trash: [1],
  },
);
assert.deepEqual(
  await run({ 1: [10, 20, 11] }, (what, id) => what == "add" && id == 20),
  {
    result: { restored: 1, left: 0, albumMissed: true },
    where: { 1: [10, 11] },
    trash: [],
  },
);
// At random: each photo in the albums it was in, or still in the trash.
let seed = 5;
const next = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
for (let i = 0; i < 300; i++) {
  const of = Object.fromEntries(
    Array.from({ length: 1 + Math.floor(next() * 30) }, (_, id) => [
      id + 1,
      albums.filter(() => next() < 0.4).map((a) => a.id),
    ]),
  );
  const { where, trash, result } = await run(of);
  for (const [id, were] of Object.entries(of))
    if (were.some((a) => a != 20)) assert.deepEqual(where[id], were);
    else assert.ok(trash.includes(+id));
  assert.equal(result.restored + result.left, Object.keys(of).length);
}
// Two deletions in a row undone as one; the albums known first are kept.
const both = together(trashed({ 1: [10, 11] }), {
  files: [file(1), file(2)],
  albumsOf: new Map([
    [1, []],
    [2, [11]],
  ]),
});
assert.deepEqual(
  both.files.map((f) => f.id),
  [1, 2],
);
assert.deepEqual([...both.albumsOf].sort(), [
  [1, [10, 11]],
  [2, [11]],
]);
console.log("undo trash: ok");
