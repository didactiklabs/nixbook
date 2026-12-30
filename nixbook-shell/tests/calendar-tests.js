// The Calendar window's layout (src/modules/common/functions/calendar_layout.js), under node.
const fs = require("fs"),
  path = require("path"),
  assert = require("assert");
process.env.TZ = "Europe/Paris";
const code = fs
  .readFileSync(
    path.join(__dirname, "../src/modules/common/functions/calendar_layout.js"),
    "utf8",
  )
  .replace(".pragma library", "");
const L = new Function(
  code +
    "; return { timed, topRow, moved, resized, weekStart, daysBetween, addDays, key, span };",
)();
let n = 0;
const test = (name, fn) => {
  fn();
  n++;
  console.log(`ok   - calendar: ${name}`);
};
const d = (day, h = 0, m = 0) => new Date(2026, 9, day, h, m); // October 2026: the clocks change on the 25th
const ev = (id, start, end, allDay = false) => ({
  id,
  start,
  end,
  allDay,
  summary: id,
  occurrence: "",
});
const cols = (slots) =>
  slots.map((s) => `${s.event.id}:${s.column}/${s.columns}`).join(" ");

test("events that don't overlap have the whole width", () =>
  assert.equal(
    cols(
      L.timed(
        [ev("a", d(5, 9), d(5, 10)), ev("b", d(5, 10), d(5, 11))],
        [d(5)],
        20,
      )[0],
    ),
    "a:0/1 b:0/1",
  ));
test("overlapping ones share it, a freed column is used again", () =>
  assert.equal(
    cols(
      L.timed(
        [
          ev("a", d(5, 9), d(5, 12)),
          ev("b", d(5, 9), d(5, 10)),
          ev("c", d(5, 10), d(5, 11)),
          ev("e", d(5, 13), d(5, 14)),
        ],
        [d(5)],
        20,
      )[0],
    ),
    "a:0/2 b:1/2 c:1/2 e:0/1",
  ));
test("two short events a few minutes apart don't cover each other", () =>
  assert.equal(
    cols(
      L.timed(
        [ev("a", d(5, 9), d(5, 9, 5)), ev("b", d(5, 9, 10), d(5, 9, 15))],
        [d(5)],
        20,
      )[0],
    ),
    "a:0/2 b:1/2",
  ));
test("an event over midnight is on both days, cut at midnight", () => {
  const [one, two] = L.timed([ev("a", d(5, 22), d(6, 2))], [d(5), d(6)], 20);
  assert.deepEqual(
    [one[0].from, one[0].to, two[0].from, two[0].to],
    [1320, 1440, 0, 120],
  );
});
test("one ending at midnight isn't on the next day; one of no length is shown", () => {
  const [one, two] = L.timed(
    [ev("a", d(5, 22), d(6)), ev("z", d(6), d(6))],
    [d(5), d(6)],
    20,
  );
  assert.equal(cols(one) + "|" + cols(two), "a:0/1|z:0/1");
});
test("all-day and day-long events are bars over their days, in lanes", () => {
  const bars = L.topRow(
    [
      ev("trip", d(4, 8), d(7, 20)),
      ev("day", d(6), d(7), true),
      ev("next", d(8), d(9), true),
    ],
    [5, 6, 7, 8].map((x) => d(x)),
  );
  assert.deepEqual(
    bars.map((b) => [b.event.id, b.first, b.last, b.lane, b.before, b.after]),
    [
      ["trip", 0, 2, 0, true, false],
      ["day", 1, 1, 1, false, false],
      ["next", 3, 3, 0, false, false],
    ],
  );
});
test("moving keeps the length, over the clock change too", () => {
  const m = L.moved(ev("a", d(24, 9), d(24, 10, 30)), 2, 45);
  assert.deepEqual([m.start, m.end], [d(26, 9, 45), d(26, 11, 15)]);
});
test("an all-day event moves by days", () =>
  assert.deepEqual(L.moved(ev("a", d(24), d(26), true), 1, 30), {
    start: d(25),
    end: d(27),
  }));
test("moving stays within the day", () => {
  assert.deepEqual(L.moved(ev("a", d(5, 9), d(5, 10)), 0, -999).start, d(5));
  assert.deepEqual(
    L.moved(ev("a", d(5, 9), d(5, 10)), 0, 9999).start,
    d(5, 23, 45),
  );
});
test("resizing: 15 minutes at least, midnight at most", () => {
  assert.deepEqual(
    L.resized(ev("a", d(5, 9), d(5, 10)), -300).end,
    d(5, 9, 15),
  );
  assert.deepEqual(L.resized(ev("a", d(5, 9), d(5, 10)), 5000).end, d(6));
});
test("resizing an event over midnight: its end stays the next day", () => {
  const night = ev("a", d(5, 22), d(6, 2));
  assert.deepEqual(L.resized(night, 30).end, d(6, 2, 30));
  assert.deepEqual(L.resized(night, 5000).end, d(7));
  assert.deepEqual(L.resized(night, -180).end, d(5, 23));
  assert.deepEqual(L.resized(ev("a", d(5, 22), d(6)), 60).end, d(6));
});
test("an event's part of each day", () => {
  assert.deepEqual(L.span(d(5, 22), d(6, 2), d(5)), { from: 1320, to: 1440 });
  assert.deepEqual(L.span(d(5, 22), d(6, 2), d(6)), { from: 0, to: 120 });
  assert.equal(L.span(d(5, 22), d(6, 2), d(7)), null);
  assert.equal(L.span(d(5, 22), d(6), d(6)), null);
});
test("the week starts on the locale's day (Qt: 1 Monday … 7 Sunday)", () => {
  assert.deepEqual(L.weekStart(d(4), 1), new Date(2026, 8, 28));
  assert.deepEqual(L.weekStart(d(4), 7), d(4));
});
console.log(`${n} passed`);
