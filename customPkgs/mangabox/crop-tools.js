// nixbook: the empty borders of a scanned page, without the page: tested at each build
// (crop-tools.test.mjs). Used by extras.js.

const cropTools = (() => {
  const MOST = 0.18; // of the page, from each side
  const KEPT = 0.008; // left around the drawing
  const INK = 40; // levels of grey away from the paper
  const MARKS = 0.006; // of a line: fewer are dust
  const WORTH = 0.02; // a border thinner than this isn't worth cutting

  // grey: the page small, a byte a pixel. Shares of it to cut from each side.
  // The paper is what its four corners are: a page drawn to its edges keeps them
  function borders(grey, width, height) {
    const none = { top: 0, right: 0, bottom: 0, left: 0 };
    const size = Math.max(2, Math.round(Math.min(width, height) * 0.03));
    const corner = (x0, y0) => {
      let sum = 0;
      for (let y = y0; y < y0 + size; y++)
        for (let x = x0; x < x0 + size; x++) sum += grey[y * width + x];
      return sum / (size * size);
    };
    const corners = [
      corner(0, 0),
      corner(width - size, 0),
      corner(0, height - size),
      corner(width - size, height - size),
    ];
    const paper = corners.reduce((a, b) => a + b) / 4;
    if (corners.some((level) => Math.abs(level - paper) > 20)) return none;

    const inked = (x, y) => Math.abs(grey[y * width + x] - paper) > INK;
    const line = (length, at) => {
      let marks = 0;
      for (let i = 0; i < length; i++) if (at(i)) marks++;
      return marks > length * MARKS;
    };
    const depth = (lines, length, at) => {
      const most = Math.floor(lines * MOST);
      let i = 0;
      while (i < most && !line(length, (j) => at(i, j))) i++;
      const share = i / lines - KEPT;
      return share > WORTH ? share : 0;
    };
    return {
      top: depth(height, width, (i, j) => inked(j, i)),
      bottom: depth(height, width, (i, j) => inked(j, height - 1 - i)),
      left: depth(width, height, (i, j) => inked(i, j)),
      right: depth(width, height, (i, j) => inked(width - 1 - i, j)),
    };
  }

  // Two pages side by side are cut and enlarged alike: their lines stay level
  function together(pages) {
    const top = Math.min(...pages.map(({ cut }) => cut.top));
    const bottom = Math.min(...pages.map(({ cut }) => cut.bottom));
    const scale = Math.min(
      1 / (1 - top - bottom),
      ...pages.map(({ cut, room }) => room / (1 - cut.left - cut.right)),
    );
    return { top, bottom, scale: Math.max(1, scale) };
  }

  return { borders, together };
})();
