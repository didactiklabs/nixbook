// nixbook: a text EPUB's own text, read once it is open: to search in it, and to say how
// long what is left takes at your pace. Nothing of it leaves the app; your pace is a
// number kept in it. Loaded after script-reading.js, before script-desktop.js.
//
// Uses script-epubreader.js's globals (epub, epubOnRelocated…) and text-tools.js.

const bookText = (() => {
  const LIMIT = 500; // passages listed
  const BESIDE = 1400; // px: a window wide enough for the list beside the page
  const BLOCKS = new Set(
    "address article aside blockquote br dd div dl dt figcaption figure footer h1 h2 h3 h4 h5 h6 header hr li main nav ol p pre section table td th tr ul".split(
      " ",
    ),
  );
  // Not the text: how a kanji is read is beside it
  const SKIPPED = new Set(["rt", "rp", "script", "style", "title", "template"]);

  //MBX A chapter's text

  // Its words as one line, each block apart. places: where each letter is in the document
  function read(doc, { ids = null, places = false } = {}) {
    const marks = {};
    const nodes = places ? [] : null;
    const offsets = places ? [] : null;
    let text = "";
    let space = ""; // what is between the last letter and the next: "block", "line", "space"

    const walk = (node) => {
      if (node.nodeType == 3 || node.nodeType == 4) {
        const data = node.data;
        for (let i = 0; i < data.length; i++) {
          const char = data[i];
          if (char == "­" || char == "​") continue;
          if (/\s/.test(char)) {
            if (char == "\n" && space != "block") space = "line";
            else space ||= "space";
            continue;
          }
          const last = text[text.length - 1];
          // A line ended in the file isn't a space in Japanese
          const joined =
            space == "line" &&
            textTools.CJK.test(last) &&
            textTools.CJK.test(char);
          if (space && last && !joined) {
            text += " ";
            nodes?.push(node);
            offsets?.push(i);
          }
          space = "";
          text += char;
          nodes?.push(node);
          offsets?.push(i);
        }
        return;
      }
      if (node.nodeType != 1) return;
      const name = node.localName;
      if (SKIPPED.has(name)) return;
      const id = node.getAttribute("id") ?? node.getAttribute("name");
      if (id && ids?.has(id)) marks[id] ??= text.length;
      const block = BLOCKS.has(name);
      if (block) space = "block";
      for (let child = node.firstChild; child; child = child.nextSibling)
        walk(child);
      if (block) space = "block";
    };
    const body = doc?.body ?? doc?.querySelector?.("body");
    if (body) walk(body);
    return { text, marks, nodes, offsets };
  }

  function rangeOf(doc, { nodes, offsets }, { from, to }) {
    if (!nodes[from] || !nodes[to - 1]) return null;
    const range = doc.createRange();
    range.setStart(nodes[from], offsets[from]);
    range.setEnd(nodes[to - 1], offsets[to - 1] + 1);
    return range;
  }

  // The chapters shown: their letters' places, looked for once
  const drawn = new WeakMap();
  function drawnText(doc) {
    if (!drawn.has(doc)) drawn.set(doc, read(doc, { places: true }));
    return drawn.get(doc);
  }

  //MBX The book's text

  let index = null; // {book, sections, chapters, total, kind, share, ready}

  function readBook() {
    const book = epub.book;
    if (!book) return null;
    if (index?.book == book) return index;
    const own = {
      book,
      sections: [],
      chapters: [],
      total: 0,
      kind: "latin",
      share: 0,
      done: false,
    };
    index = own;
    own.ready = (async () => {
      const entries = [];
      const flatten = (items) =>
        items?.forEach((item) => {
          const [path, id] = (item.href ?? "").split("#");
          const section = path ? book.spine.get(path) : null;
          if (section)
            entries.push({
              label: (item.label ?? "").trim(),
              section: section.index,
              id: id ? decodeURIComponent(id) : null,
            });
          flatten(item.subitems);
        });
      flatten(book.navigation?.toc);

      const spine = book.spine.spineItems;
      for (const section of spine) {
        if (index != own) return;
        const ids = new Set(
          entries
            .filter((entry) => entry.section == section.index && entry.id)
            .map((entry) => entry.id),
        );
        let found = { text: "", marks: {} };
        try {
          // Not section.load: the page shown and the page numbers use that copy
          found = read(await book.load(section.url), { ids });
        } catch (err) {
          console.warn("Chapter not read for the search:", err);
        }
        own.sections.push({
          index: section.index,
          section,
          start: own.total,
          text: found.text,
          folded: textTools.fold(found.text),
          marks: found.marks,
        });
        own.total += found.text.length;
        own.share = own.sections.length / spine.length;
        refreshCount();
        await new Promise((next) => setTimeout(next, 0));
      }
      const byIndex = new Map(own.sections.map((item) => [item.index, item]));
      own.chapters = entries
        .filter((entry) => byIndex.has(entry.section))
        .map(({ label, section, id }) => {
          const { start, marks } = byIndex.get(section);
          return { label, at: start + (marks[id] ?? 0) };
        })
        .sort((a, b) => a.at - b.at);
      own.kind = textTools.kindOf(own.sections.map((s) => s.text).join(" "));
      own.done = true;
      if (index == own && epub.location) showTime(epub.location);
    })();
    return own;
  }

  // Where a place of the page shown is, in letters from the start of the book
  function placeOf(cfi, sectionIndex) {
    const section = index.sections.find((item) => item.index == sectionIndex);
    const contents = epub.rendition
      .getContents()
      .find((item) => item.sectionIndex == sectionIndex);
    if (!section || !contents) return null;
    let point = null;
    try {
      point = epub.rendition.getRange(cfi);
    } catch {}
    if (!point) return null;
    const { nodes, offsets } = drawnText(contents.document);
    // The first letter that isn't before it
    let low = 0;
    let high = nodes.length;
    while (low < high) {
      const middle = (low + high) >> 1;
      if (point.comparePoint(nodes[middle], offsets[middle]) < 0)
        low = middle + 1;
      else high = middle;
    }
    return section.start + low;
  }

  function pageOf(location) {
    if (!index?.done || index.book != epub.book) return null;
    const from = placeOf(location.start.cfi, location.start.index);
    const to = placeOf(location.end.cfi, location.end.index);
    return from == null ? null : { from, to: Math.max(from, to ?? from) };
  }

  //MBX Time left

  const paceKey = (kind) => `mb00EpubPace_${kind}`;
  function pace() {
    try {
      const kept = JSON.parse(localStorage.getItem(paceKey(index.kind)));
      return kept?.chars > 0 && kept?.ms > 0 ? kept : null;
    } catch {
      return null;
    }
  }

  // The page being read, since when. Not while another window is used
  let page = null;
  const away = () =>
    setTimeout(() => {
      if (!document.hasFocus()) page = null;
    }, 0);
  window.addEventListener("blur", away);
  document.addEventListener("visibilitychange", () => {
    if (document.hidden) page = null;
  });

  function timePage(next) {
    const now = performance.now();
    if (page && next && next.from > page.from) {
      // The page after it, and not a jump
      const length = page.to - page.from;
      if (next.from <= page.to + Math.max(200, length * 0.2)) {
        const kept = textTools.addPage(
          pace(),
          index.kind,
          length,
          now - page.since,
        );
        if (kept)
          localStorage.setItem(paceKey(index.kind), JSON.stringify(kept));
      }
    }
    // The same page laid out or said again: still being read
    if (page && next && next.from == page.from) page.to = next.to;
    else page = next && document.hasFocus() ? { ...next, since: now } : null;
  }

  function showTime(location) {
    const here = pageOf(location);
    timePage(here);
    const foot = epub.ui.foot;
    foot.firstChild.textContent = foot.lastChild.textContent = "";
    if (!here || !index.total) return;
    const mine = pace();
    const left = (until) =>
      textTools.said(textTools.minutes(mine, index.kind, until - here.from));
    const next = index.chapters.find((chapter) => chapter.at > here.from);
    if (index.chapters.length)
      foot.firstChild.textContent = `${left(next?.at ?? index.total)} left in chapter`;
    foot.lastChild.textContent = `${left(index.total)} left in book`;
  }

  const footShown = () => epubPref("TimeLeft", "on") != "off";
  function applyFoot() {
    epub.ui?.root.classList.toggle("with-foot", footShown());
  }

  //MBX Search

  let panel = null;
  let input = null;
  let count = null;
  let list = null;
  let back = null;
  let hits = [];
  let current = -1;
  let looking = 0;
  // Looking isn't reading: until the list is closed the place found isn't kept as where
  // you are, and Back goes to where you were
  let origin = null;
  let peeking = false;
  let turned = 0;

  const isOpen = () => !!panel && !panel.hidden;
  const beside = () => window.innerWidth >= BESIDE;

  function button(icon, title, action) {
    const element = document.createElement("button");
    element.className = "epub-btn";
    element.innerHTML = `<span class="ico icon-${icon}"></span>`;
    element.title = title;
    element.setAttribute("aria-label", title);
    element.addEventListener("click", action);
    return element;
  }

  function buildPanel(ui) {
    panel = document.createElement("div");
    panel.className = "epub-search";
    panel.hidden = true;
    const row = document.createElement("div");
    row.className = "search-row";
    input = document.createElement("input");
    input.type = "text";
    input.placeholder = "Search in this book";
    input.spellcheck = false;
    row.append(
      input,
      button("chevron-up", "The one before (Shift+Enter)", () => step(-1)),
      button("chevron-down", "The next one (Enter)", () => step(1)),
      button("x", "Close (Esc)", () => close()),
    );
    count = document.createElement("div");
    count.className = "search-count";
    back = button("undo-2", "", goBackTo);
    back.classList.add("search-back");
    back.append(" Back to where you were");
    list = document.createElement("div");
    list.className = "search-list";
    panel.append(row, count, back, list);
    ui.root.append(panel);

    let timer = null;
    input.addEventListener("input", () => {
      clearTimeout(timer);
      timer = setTimeout(look, 200);
    });
    list.addEventListener("click", (event) => {
      const line = event.target.closest("button");
      if (!line) return;
      line.blur(); // the arrows turn the pages again
      goTo(Number(line.dataset.hit));
    });
    // What is typed here doesn't turn the pages
    panel.addEventListener("keydown", (event) => {
      event.stopPropagation();
      if (event.isComposing || event.target != input) return;
      const by = { Enter: event.shiftKey ? -1 : 1, ArrowDown: 1, ArrowUp: -1 };
      if (!by[event.key]) return;
      event.preventDefault();
      step(by[event.key]);
    });

    const open = button("search", "Search in this book (Ctrl+F)", toggle);
    ui.root.querySelector("#epubFontDown").before(open);

    ui.foot = document.createElement("div");
    ui.foot.className = "epub-foot";
    ui.foot.title =
      "At the pace you read: an average one at first, yours after a few pages";
    ui.foot.append(
      document.createElement("span"),
      document.createElement("span"),
    );
    ui.viewer.after(ui.foot);
    applyFoot();
  }

  function open() {
    if (!epub.rendition) return;
    readBook();
    const selected = epub.rendition
      .getContents()
      .map((contents) => contents.window.getSelection()?.toString().trim())
      .find((text) => text && text.length < 200);
    if (selected) input.value = selected;
    if (!isOpen()) {
      panel.hidden = false;
      epubShowBars(false);
      if (beside()) {
        epub.ui.root.classList.add("searching");
        resized();
      }
    }
    back.hidden = !origin;
    input.focus();
    input.select();
    if (input.value) look();
  }

  function close(keepMarks = false) {
    if (!isOpen()) return;
    panel.hidden = true;
    input.blur();
    if (!keepMarks) {
      looking++;
      hits = [];
      current = -1;
      markAll();
    }
    stay();
    if (epub.ui.root.classList.contains("searching")) {
      epub.ui.root.classList.remove("searching");
      resized();
    }
  }

  // The page has another width: as when the window has, which the app lays out again on
  // the same passage
  function resized() {
    epub.anchor ??= epub.location?.start.cfi ?? null;
    window.dispatchEvent(new Event("resize"));
  }

  const toggle = () => (isOpen() ? close() : open());

  // Reading goes on from here
  function stay() {
    if (!peeking) return;
    peeking = false;
    if (epub.location) epubOnRelocated(epub.location);
  }

  function goBackTo() {
    const place = origin;
    if (!place) return;
    origin = null;
    peeking = false;
    back.hidden = true;
    current = -1;
    refreshList();
    epub.anchor = place.start.cfi;
    epub.rendition.display(epub.anchor);
  }

  function refreshCount() {
    if (!isOpen()) return;
    if (!index.done) {
      count.textContent = `Reading the book… ${Math.round(index.share * 100)}%`;
    } else if (!input.value.trim()) {
      count.textContent = "";
    } else {
      const many = hits.length >= LIMIT ? `The first ${LIMIT}` : hits.length;
      const words = hits.length == 1 ? "passage" : "passages";
      count.textContent = !hits.length
        ? "Not in this book"
        : `${current >= 0 ? `${current + 1} of ` : ""}${many} ${words}`;
    }
  }

  async function look() {
    const turn = ++looking;
    const own = readBook();
    if (!own) return;
    refreshCount();
    await own.ready;
    if (turn != looking || index != own || !isOpen()) return;
    hits = textTools.find(own.sections, input.value, LIMIT);
    current = -1;
    fillList();
    markAll();
  }

  function fillList() {
    const byIndex = new Map(index.sections.map((item) => [item.index, item]));
    const lines = [];
    let chapter = null;
    hits.forEach((hit, number) => {
      const section = byIndex.get(hit.section);
      const at = section.start + hit.from;
      const here = index.chapters.findLast((item) => item.at <= at);
      if (here && here != chapter) {
        const title = document.createElement("div");
        title.className = "search-chapter";
        title.textContent = here.label;
        lines.push(title);
      }
      chapter = here;
      const line = document.createElement("button");
      line.dataset.hit = number;
      const { before, found, after } = textTools.around(section.text, hit);
      const mark = document.createElement("mark");
      mark.textContent = found;
      line.append(before, mark, after);
      lines.push(line);
    });
    list.replaceChildren(...lines);
    list.scrollTop = 0;
    refreshList();
  }

  function refreshList() {
    refreshCount();
    list.querySelector(".chosen")?.classList.remove("chosen");
    const line = list.querySelector(`[data-hit="${current}"]`);
    line?.classList.add("chosen");
    line?.scrollIntoView({ block: "nearest" });
  }

  // From the page shown: the first time, the next one from there
  function step(by) {
    if (!hits.length) return;
    let next = current + by;
    if (current < 0) {
      const here = epub.location ? pageOf(epub.location) : null;
      const at = (hit) =>
        index.sections.find((item) => item.index == hit.section).start +
        hit.from;
      next = here ? hits.findIndex((hit) => at(hit) >= here.from) : 0;
      if (by < 0) next = (next < 0 ? hits.length : next) - 1;
    }
    goTo((next + hits.length) % hits.length);
  }

  async function goTo(number) {
    const hit = hits[number];
    const own = index;
    const { section } = own.sections.find((item) => item.index == hit.section);
    const doc = await own.book.load(section.url);
    if (index != own || hits[number] != hit) return;
    const range = rangeOf(doc, read(doc, { places: true }), hit);
    if (!range) return;
    if (!peeking) {
      origin = epub.location;
      // Saved now: the app waits a moment, and would save the place found
      clearTimeout(epub.syncTimer);
      if (origin)
        epubSyncBook(
          epub.bookId,
          epubCurrentProgression(origin),
          !!origin.atEnd,
        );
    }
    peeking = true;
    turned = 0;
    page = null;
    current = number;
    back.hidden = !origin;
    refreshList();
    // Kept until a page is turned: another width keeps this passage in sight
    epub.anchor = section.cfiFromRange(range);
    await epub.rendition.display(epub.anchor);
    if (index != own) return;
    markAll();
    if (!beside()) close(true);
  }

  // The words found, on the page: painted over, its text isn't touched
  function mark(contents) {
    const { CSS, Highlight } = contents.window;
    if (!CSS?.highlights) return;
    CSS.highlights.delete("found");
    CSS.highlights.delete("found-now");
    const here = hits.filter((hit) => hit.section == contents.sectionIndex);
    if (!here.length) return;
    const doc = contents.document;
    const places = drawnText(doc);
    const all = new Highlight();
    const now = new Highlight();
    now.priority = 1;
    here.forEach((hit) => {
      const range = rangeOf(doc, places, hit);
      if (range) (hit == hits[current] ? now : all).add(range);
    });
    CSS.highlights.set("found", all);
    CSS.highlights.set("found-now", now);
  }

  const markAll = () => epub.rendition?.getContents().forEach(mark);

  //MBX In the reader

  const appBuildUI = epubBuildUI;
  epubBuildUI = () => {
    const ui = appBuildUI();
    if (!panel) buildPanel(ui);
    return ui;
  };

  const appPrepareFont = epubPrepareFont;
  epubPrepareFont = (contents) => {
    const style = contents.document.createElement("style");
    style.textContent = `
      ::highlight(found) { background-color: color-mix(in srgb, var(--accent, #ffc400) 35%, transparent) }
      ::highlight(found-now) { background-color: var(--accent, #ffc400); color: var(--on-accent, #000000) }`;
    contents.document.head.append(style);
    const ready = appPrepareFont(contents);
    if (hits.length) mark(contents);
    return ready;
  };

  const appRelocated = epubOnRelocated;
  epubOnRelocated = (location) => {
    if (!peeking) return appRelocated(location);
    epub.location = location;
    epubUpdateProgress(location);
  };

  const appUpdateProgress = epubUpdateProgress;
  epubUpdateProgress = (location) => {
    appUpdateProgress(location);
    showTime(location);
  };

  const appTurn = epubTurn;
  epubTurn = (forward) => {
    // A few pages on: read from there
    if (peeking && ++turned >= 3) stay();
    if (!isOpen() && hits.length) {
      hits = [];
      current = -1;
      markAll();
    }
    appTurn(forward);
  };

  const appDestroyBook = epubDestroyBook;
  epubDestroyBook = () => {
    // Closed while looking: you are where you were
    if (peeking && origin) epub.location = origin;
    peeking = false;
    origin = null;
    page = null;
    hits = [];
    current = -1;
    looking++;
    index = null;
    if (panel) {
      panel.hidden = true;
      input.value = "";
      count.textContent = "";
      list.replaceChildren();
      epub.ui.root.classList.remove("searching");
      epub.ui.foot.firstChild.textContent = "";
      epub.ui.foot.lastChild.textContent = "";
    }
    appDestroyBook();
  };

  // Once the first page is there, after the app's own count of the pages has begun
  const appDisplayStart = epubDisplayStart;
  epubDisplayStart = async (bookId) => {
    await appDisplayStart(bookId);
    const book = epub.book;
    setTimeout(() => {
      if (epub.book == book) readBook();
    }, 3000);
  };

  return { open, close, isOpen, applyFoot };
})();
