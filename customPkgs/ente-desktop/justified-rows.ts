/**
 * nixbook: the gallery's rows with each photo in its own proportions, as
 * Immich lays them out: a row takes photos until it is full, then its height
 * is set so that they fill it exactly. No React here (justified-rows.test.mjs
 * runs it alone).
 */

/** Wider or taller than these, a photo is cropped. */
const ratioMin = 0.5;
const ratioMax = 3.5;

/** Room for a day's date above its photos (px). */
const groupWidthMin = 168;

/** Between two days on the same row (px). */
const groupGap = 44;

export interface JustifiedRow {
  /** The photos' height (px), without the gap under them. */
  height: number;
  /** Each day (or the only list) of the row: where its photos are in it. */
  groups: {
    /** Which of the given lists. */
    list: number;
    /** From this photo of the list… */
    start: number;
    /** …to this one, not included. */
    end: number;
  }[];
  /** CSS grid columns: for the photos, and for the dates above them. */
  columns: string;
  dateColumns: string;
  /** The row starts its lists: their dates go above it. */
  first: boolean;
}

export const clampRatio = (ratio: number | undefined) =>
  ratio && Number.isFinite(ratio) && ratio > 0
    ? Math.min(ratioMax, Math.max(ratioMin, ratio))
    : 1;

/** The height rows aim at, for a width. */
export const targetRowHeight = (width: number) => (width >= 720 ? 200 : 120);

const px = (n: number) => `${Math.round(n * 100) / 100}px`;
const sum = (xs: number[]) => xs.reduce((a, x) => a + x, 0);

/**
 * The rows for {@link lists} (each a day's photos, as width / height), in
 * {@link width} px with {@link gap} px between two photos. Days that fit
 * together share a row.
 */
export const justifiedRows = (
  lists: number[][],
  width: number,
  gap: number,
  target = targetRowHeight(width),
): JustifiedRow[] => {
  const rows: JustifiedRow[] = [];
  const natural = (ratios: number[]) =>
    sum(ratios) * target + (ratios.length - 1) * gap;

  // Small days waiting for others to share their row.
  let shared: number[] = [];
  let sharedWidth = 0;
  const flush = () => {
    if (!shared.length) return;
    const widths = shared.map((list) => natural(lists[list]!));
    rows.push({
      height: target,
      groups: shared.map((list) => ({
        list,
        start: 0,
        end: lists[list]!.length,
      })),
      // The grid puts its own gap on each side of ours.
      columns: shared
        .map((list, i) => {
          const photos = lists[list]!.map((r) => px(r * target));
          const room = Math.max(0, groupWidthMin - widths[i]!);
          return i < shared.length - 1
            ? `${photos.join(" ")} ${px(groupGap + room)}`
            : photos.join(" ");
        })
        .join(" "),
      dateColumns: widths
        .map((w) => px(Math.max(w, groupWidthMin)))
        .join(` ${px(groupGap)} `),
      first: true,
    });
    shared = [];
    sharedWidth = 0;
  };

  lists.forEach((ratios, list) => {
    if (!ratios.length) return;
    const own = natural(ratios);
    if (own <= width) {
      const needed = Math.max(own, groupWidthMin);
      const between = shared.length ? groupGap + 2 * gap : 0;
      if (sharedWidth + between + needed > width) flush();
      sharedWidth += (shared.length ? groupGap + 2 * gap : 0) + needed;
      shared.push(list);
      return;
    }

    // More than a row: full ones, then what is left at the usual height.
    flush();
    let start = 0;
    while (start < ratios.length) {
      let end = start;
      let total = 0;
      const heightOf = (n: number, t: number) => (width - (n - 1) * gap) / t;
      while (end < ratios.length) {
        total += ratios[end]!;
        end++;
        if (heightOf(end - start, total) <= target) break;
      }
      let height = heightOf(end - start, total);
      if (height > target) {
        height = target; // the last, not full
      } else if (end - start > 1) {
        // One photo fewer, when that is nearer the usual height.
        const fewer = heightOf(end - start - 1, total - ratios[end - 1]!);
        if (fewer / target < target / height) {
          end--;
          height = fewer;
        }
      }
      rows.push({
        height,
        groups: [{ list, start, end }],
        columns: ratios
          .slice(start, end)
          .map((r) => px(r * height))
          .join(" "),
        dateColumns: px(width),
        first: start == 0,
      });
      start = end;
    }
  });
  flush();
  return rows;
};

/**
 * Where a row's photos are across it: each one's middle (px), in order.
 * {@link counts}: how many photos each of its groups has.
 */
export const photoCentres = (
  columns: string,
  counts: number[],
  gap: number,
) => {
  const widths = columns.split(" ").map(parseFloat);
  const centres: number[] = [];
  let x = 0;
  let column = 0;
  counts.forEach((count, group) => {
    // The column between two days.
    if (group) x += widths[column++]! + gap;
    for (let i = 0; i < count; i++) {
      const width = widths[column++]!;
      centres.push(x + width / 2);
      x += width + gap;
    }
  });
  return centres;
};

/** The sizes the rows' height goes through, and its limits (of the usual). */
const zoomMin = 0.4;
const zoomMax = 2.4;

export const clampZoom = (zoom: number) =>
  Number.isFinite(zoom) && zoom > 0
    ? Math.min(zoomMax, Math.max(zoomMin, zoom))
    : 1;
