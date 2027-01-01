// nixbook: what both readers lacked. Text EPUBs: notes read where they are called, the
// next book at the end, a book opened again without fetching it. Pages: their empty
// borders cut off, and the pairs moved by one. Loaded after script-book-text.js, before
// script-desktop.js; uses the same globals, and crop-tools.js.

const extras = (() => {
  const stored = (key, fallback) =>
    localStorage.getItem(`mb00${key}`) ?? fallback;

  //MBX Notes, where they are called

  const INLINE = new Set(
    "em i strong b sup sub small cite q span ruby rt rp br".split(" "),
  );
  const NOTE_LENGTH = 2500;
  let note = null;

  function closeNote() {
    note?.remove();
    note = null;
  }

  // Its text and its emphasis only: nothing of the book's own runs or loads here
  function copyText(from, to, skip) {
    from.childNodes.forEach((child) => {
      if (child.nodeType == 3) return to.append(child.data);
      if (child.nodeType != 1 || skip(child)) return;
      const name = child.localName;
      if (INLINE.has(name)) {
        const copy = document.createElement(name);
        copyText(child, copy, skip);
        return to.append(copy);
      }
      if (to.textContent.trim() && !["a"].includes(name))
        to.append(document.createElement("br"));
      copyText(child, to, skip);
    });
  }

  const typeOf = (element) =>
    `${element.getAttribute("epub:type") ?? ""} ${element.getAttribute("role") ?? ""}`;

  // A number, a star, in brackets or raised: what calls a note, not a cross-reference
  function callsNote(link) {
    if (/noteref/.test(typeOf(link))) return true;
    const text = link.textContent.trim();
    if (!/^[[(]?(\d{1,4}|[*†‡§]{1,3}|[a-z]|注\d*)[\])]?$/i.test(text))
      return false;
    return (
      !!link.closest("sup") ||
      !!link.querySelector("sup") ||
      /^[[(*†‡§注]/.test(text) ||
      link.ownerDocument.defaultView.getComputedStyle(link).verticalAlign ==
        "super"
    );
  }

  // The element a link names is the note, or only marks where it starts
  function noteAt(doc, id) {
    let element = doc.getElementById(id);
    if (!element) return null;
    if (!element.textContent.trim() || element.localName == "a")
      element = element.closest("li, aside, p, dd, div, td") ?? element;
    const text = element.textContent.trim();
    return text && text.length <= NOTE_LENGTH ? element : null;
  }

  async function openNote(link, href, contents) {
    const [path, id] = href.split("#");
    if (!id) return false;
    const here = epub.book.spine.get(contents.sectionIndex);
    let section = here;
    if (path) {
      const base = `https://book/${here.href}`;
      const target = decodeURIComponent(new URL(path, base).pathname.slice(1));
      section = epub.book.spine.spineItems.find(
        (item) => decodeURIComponent(item.href) == target,
      );
    }
    if (!section) return false;
    const doc = await epub.book.load(section.url);
    const element = noteAt(doc, decodeURIComponent(id));
    if (!element) return false;

    closeNote();
    note = document.createElement("div");
    note.className = "epub-note";
    const text = document.createElement("div");
    text.className = "note-text";
    // Not the links back to where one is
    copyText(
      element,
      text,
      (child) =>
        child.localName == "a" &&
        (/backlink/.test(typeOf(child)) ||
          /^(back|return|retour|zurück|戻る|[↩↑↵⤴^][\ufe0e\ufe0f]?)$/i.test(
            child.textContent.trim(),
          )),
    );
    const go = document.createElement("button");
    go.className = "epub-btn";
    go.textContent = "Go to the note";
    go.addEventListener("click", () => {
      closeNote();
      epub.anchor = null;
      epub.rendition.display(`${section.href}#${id}`);
    });
    note.append(text, go);
    epub.ui.root.append(note);

    // Under the call, or above it
    const frame = contents.window.frameElement.getBoundingClientRect();
    const at = link.getBoundingClientRect();
    const box = note.getBoundingClientRect();
    const x = frame.left + at.left + at.width / 2 - box.width / 2;
    const below = frame.top + at.bottom + 10;
    const fits = below + box.height < window.innerHeight - 16;
    note.style.left = `${Math.max(12, Math.min(x, window.innerWidth - box.width - 12))}px`;
    note.style.top = `${fits ? below : Math.max(12, frame.top + at.top - box.height - 10)}px`;
    return true;
  }

  const appPrepareFont = epubPrepareFont;
  epubPrepareFont = (contents) => {
    contents.document.addEventListener(
      "click",
      (event) => {
        const link = event.target.closest?.("a[href]");
        if (!link) return closeNote();
        const href = link.getAttribute("href");
        if (/^[a-z]+:/i.test(href) || !href.includes("#") || !callsNote(link))
          return;
        event.preventDefault();
        event.stopPropagation();
        openNote(link, href, contents)
          .catch((err) => console.warn("Note not read:", err))
          .then((shown) => {
            if (!shown) link.onclick?.(event); // the library's own way there
          });
      },
      true,
    );
    return appPrepareFont(contents);
  };

  //MBX The end of a text book

  let end = null;

  function closeEnd() {
    end?.remove();
    end = null;
  }

  async function showEnd() {
    const bookId = epub.bookId;
    end = document.createElement("div");
    end.className = "epub-end";
    epub.ui.root.append(end);
    const panel = end;
    const title = document.createElement("div");
    title.className = "end-title";
    title.textContent = "The end";
    const row = document.createElement("div");
    row.className = "end-row";
    const button = (text, action, main) => {
      const element = document.createElement("button");
      element.className = `epub-btn${main ? " chosen" : ""}`;
      element.textContent = text;
      element.addEventListener("click", action);
      row.append(element);
      return element;
    };
    button("Keep reading this one", closeEnd);
    button("Close the book", () => epubReaderExit());
    panel.append(title, row);

    const next = await callAPI(
      `c_books${bookId}next`,
      `/api/v1/books/${bookId}/next`,
    ).catch(() => null);
    if (end != panel || !next) return;
    const line = document.createElement("div");
    line.className = "end-next";
    const cover = document.createElement("img");
    cover.alt = "";
    fetchMedia(`${mb.baseUrl}/api/v1/books/${next.id}/thumbnail`, false).then(
      (url) => (cover.src = url),
    );
    const name = document.createElement("div");
    name.textContent = next.metadata?.title ?? next.name;
    line.append(cover, name);
    title.after(line);
    title.textContent = "Next in the series";
    panel.next = () => {
      const direction = rd.direction;
      epubReaderExit();
      setTimeout(() => navigateToReadBook(next, direction), 400);
    };
    button("Read it", panel.next, true).focus({ preventScroll: true });
  }

  const appTurn = epubTurn;
  epubTurn = (forward) => {
    closeNote();
    // Already said, and on again: the next one
    if (end) return forward ? end.next?.() : closeEnd();
    if (forward && epub.location?.atEnd) return showEnd();
    appTurn(forward);
  };

  const appDestroyBook = epubDestroyBook;
  epubDestroyBook = () => {
    closeNote();
    closeEnd();
    appDestroyBook();
  };

  //MBX A text book read lately, without fetching it again

  // The latest few, in the app's own cache (emptied when signing out), as long as the
  // server's file is the same
  const FILES = 6;
  const stamps = new Map();
  const appRemember = epubRememberBook;
  epubRememberBook = (book) => {
    if (book?.id)
      stamps.set(book.id, `${book.fileLastModified}:${book.sizeBytes}`);
    appRemember(book);
  };

  const appFetch = epubFetchArrayBuffer;
  epubFetchArrayBuffer = async (bookId, onProgress) => {
    const stamp = stamps.get(bookId);
    if (!stamp) return appFetch(bookId, onProgress);
    const key = `epub:${mb.baseUrl}:${mb.currentUserId}:${bookId}`;
    const db = await openIndexedDB();
    const kept = await getCachedMedia(db, key).catch(() => null);
    let list = JSON.parse(stored("EpubFiles", "[]")).filter((k) => k != key);
    const data =
      kept?.stamp == stamp ? kept.data : await appFetch(bookId, onProgress);
    list.unshift(key);
    const gone = list.splice(FILES);
    localStorage.setItem("mb00EpubFiles", JSON.stringify(list));
    if (kept?.stamp != stamp) {
      cacheMedia(db, key, { stamp, data: data.slice(0) }).catch(() => {});
      const store = db.transaction("media", "readwrite").objectStore("media");
      gone.forEach((old) => store.delete(old));
    }
    return data;
  };

  //MBX Pages without their empty borders

  const cropOn = () => stored("Crop", "0") == "1";
  const cuts = new WeakMap(); // an image of a page → what to cut off it

  function cutOf(image) {
    if (cuts.has(image)) return cuts.get(image);
    const height = 400;
    const width = Math.round(
      (height * image.naturalWidth) / image.naturalHeight,
    );
    const canvas = new OffscreenCanvas(width, height);
    const context = canvas.getContext("2d", { willReadFrequently: true });
    context.drawImage(image, 0, 0, width, height);
    const { data } = context.getImageData(0, 0, width, height);
    const grey = new Uint8Array(width * height);
    for (let i = 0; i < grey.length; i++)
      grey[i] =
        data[i * 4] * 0.3 + data[i * 4 + 1] * 0.59 + data[i * 4 + 2] * 0.11;
    const cut = cropTools.borders(grey, width, height);
    cuts.set(image, cut);
    return cut;
  }

  function cropSpread(spread) {
    const pages = [spread.pageObjL, spread.pageObjR].filter(
      (page) => page?.pageNum && page.uiPage.naturalWidth > 50,
    );
    const on = cropOn() && !rd.webtoon && spread.spreadKind != "double-spread";
    if (!on) {
      pages.forEach(({ uiPage }) => {
        uiPage.style.transform = uiPage.style.clipPath = "";
      });
      return;
    }
    const measured = pages.map(({ uiPage, uiContainer }) => ({
      uiPage,
      cut: cutOf(uiPage),
      room: uiContainer.clientWidth / uiPage.clientWidth || 1,
    }));
    if (!measured.length) return;
    const { top, bottom, scale } = cropTools.together(measured);
    measured.forEach(({ uiPage, cut }) => {
      // Against the spine: the left page's right edge, the right page's left one
      const left = uiPage == spread.pageObjL?.uiPage;
      const inner = left ? cut.right : -cut.left;
      uiPage.style.transformOrigin = left ? "100% 50%" : "0% 50%";
      uiPage.style.transform = `translate(${inner * scale * 100}%, ${((bottom - top) / 2) * scale * 100}%) scale(${scale})`;
      uiPage.style.clipPath = `inset(${top * 100}% ${cut.right * 100}% ${bottom * 100}% ${cut.left * 100}%)`;
    });
  }

  const spreadOf = (image) =>
    rd.spreadsArray.find(
      ({ pageObjL, pageObjR }) =>
        pageObjL?.uiPage == image || pageObjR?.uiPage == image,
    );
  readerViewer.addEventListener(
    "load",
    ({ target }) => {
      if (!cropOn() || !target.matches?.("img.page")) return;
      const spread = spreadOf(target);
      if (spread) cropSpread(spread);
    },
    true,
  );

  const button = (id, icon, action) => {
    const element = document.createElement("span");
    element.id = id;
    element.className = `reader-buttons press-button pill-mid ico icon-${icon}`;
    element.addEventListener("click", action);
    readerPaper.before(element);
    return element;
  };

  const cropButton = button("readerCrop", "crop", toggleCrop);
  function showCrop() {
    cropButton.classList.toggle("off", !cropOn());
    cropButton.title = `Cut off the empty borders: ${cropOn() ? "on" : "off"} (C)`;
  }
  function toggleCrop() {
    localStorage.setItem("mb00Crop", cropOn() ? "0" : "1");
    showCrop();
    rd.spreadsArray.forEach(cropSpread);
  }
  showCrop();

  //MBX Pairs moved by one

  // Two halves of a drawing on two different screens: a page was left out of the scan
  const shiftKey = () => `mb00Shifted_${rd.bookId}`;
  const shiftButton = button("readerShift", "book-copy", toggleShift);
  shiftButton.title = "Pair the pages the other way (S)";
  function toggleShift() {
    if (rd.webtoon || !rd.spreadsArray.length) return;
    if (localStorage.getItem(shiftKey())) localStorage.removeItem(shiftKey());
    else localStorage.setItem(shiftKey(), "1");
    const spread = rd.spreadsArray[rd.currentSpreadIndex];
    const pages = [spread.pageObjL, spread.pageObjR]
      .map((page) => Number(page?.pageNum))
      .filter(Boolean);
    openBookReader(
      rd.libraryId,
      rd.seriesId,
      rd.bookId,
      rd.direction,
      Math.min(...pages),
    );
  }

  return {
    toggleCrop,
    toggleShift,
    // Something open over the page: Escape closes it first
    close: () => {
      const open = note || end;
      closeNote();
      closeEnd();
      return !!open;
    },
  };
})();
