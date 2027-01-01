// nixbook: MangaBox's two readers (pages, text EPUBs) with a mouse and a keyboard.
//
// They were made for touch: the bars opened by a tap in the middle of the page only.
// Here the pointer at the top or the bottom edge shows that bar, a button beside the
// window's own keeps both, the wheel and the usual keys turn the pages, and what isn't
// used goes away, pointer included. Loaded last: it wraps the app's own functions.
//
// Uses index.html's globals (mb, rd, controlPanel, readerContainer…) and
// script-epubreader.js's (epub, epubShowBars…).

(() => {
  const TOP_EDGE = 56;
  const BOTTOM_EDGE = 40;
  const HIDE_DELAY = 400;
  const IDLE_DELAY = 2200;
  const INTRO = 2500;
  const SIDE = 0.285; // the page's click zones: index.html's grid is 1fr 1.5fr 1fr
  const EPUB_SIDE = 0.3;
  const BARS =
    "#topControls, #bottomControls, #zoomControls, #thumbStrip, #thumbStripWT, " +
    "#thumbStripButton, #thumbStripButtonWT, #nextBookPanel, #prevBookPanel, .epub-bar, .epub-type, .epub-search, .epub-note, .epub-end, #windowControls";

  const body = document.body;
  let peek = null; // 'top' | 'bottom': the bar shown because the pointer is there
  let hideTimer = null;
  let idleTimer = null;
  let overBar = false;
  const frames = new Set(); // the EPUB's own documents, each with its pointer

  const reader = () =>
    epubReaderActive()
      ? "epub"
      : !isSectionHidden(readerContainer)
        ? "pages"
        : null;

  //MBX Bars

  // Both bars, opened by a click or the menu button: they stay until asked to go
  function menuOpen() {
    if (reader() == "epub")
      return epub.ui.root.classList.contains("epub-bars-visible");
    return !peek && !isSectionHidden(controlPanel);
  }

  function showPeek(which) {
    clearTimeout(hideTimer);
    if (!reader() || menuOpen() || peek == which) return;
    peek = which;
    body.dataset.peek = which;
    if (reader() == "pages") sectionShow(controlPanel);
  }

  function endPeek() {
    clearTimeout(hideTimer);
    if (!peek) return;
    peek = null;
    delete body.dataset.peek;
    sectionHide(controlPanel);
  }

  function endPeekSoon(delay = HIDE_DELAY) {
    clearTimeout(hideTimer);
    hideTimer = setTimeout(() => {
      // A chapter list left open keeps its bar
      if (overBar || document.activeElement?.matches?.(".epub-toc:focus"))
        return endPeekSoon();
      endPeek();
    }, delay);
  }

  // The app's own toggle, from a click in the middle of the page or its code. Turning
  // past the last page opens the bars (the next book is there): never closes them again
  let turning = false;
  const appHandleArrow = handleArrow;
  handleArrow = (direction) => {
    turning = true;
    try {
      appHandleArrow(direction);
    } finally {
      turning = false;
    }
  };
  const appToggleMenu = toggleMenu;
  toggleMenu = () => {
    if (turning && menuOpen()) return;
    endPeek();
    appToggleMenu();
  };
  const appShowBars = epubShowBars;
  epubShowBars = (show) => {
    endPeek();
    appShowBars(show);
  };

  function toggleBars() {
    if (reader() == "epub") epubShowBars(!menuOpen());
    else if (reader()) toggleMenu();
  }

  //MBX Pointer

  function setCursor(cursor) {
    frames.forEach((doc) => {
      if (!doc.defaultView) frames.delete(doc);
      else doc.documentElement.style.setProperty("cursor", cursor, "important");
    });
  }

  function wake() {
    clearTimeout(idleTimer);
    body.classList.add("pointer-awake");
    idleTimer = setTimeout(() => {
      if (overBar || menuOpen()) return wake();
      body.classList.remove("pointer-awake");
      delete body.dataset.side;
      setCursor("none");
    }, IDLE_DELAY);
  }

  let lastX = -1;
  let lastY = -1;

  function pointerMoved(x, y, target) {
    const kind = reader();
    // Chromium sends a move without one when what is under the pointer changes
    if (!kind || (x == lastX && y == lastY)) return;
    lastX = x;
    lastY = y;
    overBar = !!target?.closest?.(BARS);
    wake();

    const zone = kind == "epub" ? EPUB_SIDE : SIDE;
    const share = x / window.innerWidth;
    const side =
      overBar || (rd.webtoon && kind == "pages")
        ? null
        : share < zone
          ? "left"
          : share > 1 - zone
            ? "right"
            : null;
    if (side) body.dataset.side = side;
    else delete body.dataset.side;
    setCursor(side ? "pointer" : "default");

    if (y <= TOP_EDGE) showPeek("top");
    else if (y >= window.innerHeight - BOTTOM_EDGE) showPeek("bottom");
    else if (overBar) clearTimeout(hideTimer);
    else if (peek) endPeekSoon();
  }

  document.addEventListener(
    "mousemove",
    (event) => pointerMoved(event.clientX, event.clientY, event.target),
    true,
  );
  document.documentElement.addEventListener("mouseleave", () => {
    overBar = false;
    delete body.dataset.side;
    if (peek) endPeekSoon();
  });

  //MBX Turning pages

  // In the book's own direction: a Japanese manga's next page is on the left
  function turn(forward) {
    if (reader() == "epub") {
      epubTurn(forward);
      epubShowBars(false);
    } else {
      (forward != (!rd.webtoon && rd.rtl)
        ? handleRightArrow
        : handleLeftArrow)();
    }
  }

  // One page for a notch of the wheel, and one for a whole swipe on a touchpad
  let wheelSum = 0;
  let wheelLast = 0;
  let wheelTurned = false;

  function wheelMoved(event) {
    const kind = reader();
    if (!kind || isModalVisible()) return;
    if (window.visualViewport.scale > 1) return; // pinched: the wheel moves the picture
    if (event.target?.closest?.(BARS)) return;
    const notch = Math.abs(event.deltaY) >= 100;
    if (event.ctrlKey) {
      if (!notch) return; // a pinch
      event.preventDefault();
      const larger = event.deltaY < 0;
      if (kind == "epub") epubChangeFont(larger ? 10 : -10);
      else larger ? readerScaleUp() : readerScaleDown();
      return;
    }
    if (kind == "pages" && rd.webtoon) return; // scrolls by itself
    event.preventDefault();

    const quiet = event.timeStamp - wheelLast;
    wheelLast = event.timeStamp;
    if (quiet > 150 || (notch && quiet > 40)) {
      wheelSum = 0;
      wheelTurned = false;
    }
    const sideways = Math.abs(event.deltaX) > Math.abs(event.deltaY);
    wheelSum += sideways ? event.deltaX : event.deltaY;
    if (wheelTurned || Math.abs(wheelSum) < 50) return;
    wheelTurned = true;
    if (!sideways) turn(wheelSum > 0);
    else if (wheelSum > 0) handleRightArrow();
    else handleLeftArrow();
  }

  document.addEventListener("wheel", wheelMoved, {
    passive: false,
    capture: true,
  });

  //MBX Keys

  function closeReader() {
    endPeek();
    if (reader() == "epub") return epubReaderExit();
    hideMenu();
    handleCloseReader();
  }

  function scrollWebtoon(share) {
    webtoonContainer.scrollBy({
      top: share * webtoonContainer.clientHeight,
      behavior: "smooth",
    });
  }

  function goToEnd(last) {
    if (reader() == "pages") return jumpToSpread(last ? spreadsTotal() - 1 : 0);
    if (epub.book?.locations.length()) epubSeek(last ? 1 : 0);
  }

  // true: done here, the app doesn't see the key
  function keyPressed(event) {
    const kind = reader();
    if (isModalVisible()) return false;
    if (event.key == "F11") {
      toggleFullscreen();
      return true;
    }
    if (event.altKey && event.key == "ArrowLeft") {
      kind ? closeReader() : goBack();
      return true;
    }
    if (event.ctrlKey && event.key == "f" && !kind) {
      searchInput.focus();
      searchInput.select();
      return true;
    }
    if (event.ctrlKey && event.key == "f" && kind == "epub") {
      bookText.open();
      return true;
    }
    if (event.key == "Escape" && !kind) {
      if (event.target == searchInput) searchInput.blur();
      else if (isLogoScreenHidden()) goBack();
      return true;
    }
    if (!kind || event.ctrlKey || event.altKey || event.metaKey) return false;
    if (
      event.target?.matches?.("input, textarea, select") &&
      event.key != "Escape"
    )
      return false;

    const webtoon = kind == "pages" && rd.webtoon;
    switch (event.key) {
      case " ":
        webtoon
          ? scrollWebtoon(event.shiftKey ? -0.85 : 0.85)
          : turn(!event.shiftKey);
        return true;
      case "PageDown":
      case "PageUp":
        webtoon
          ? scrollWebtoon(event.key == "PageUp" ? -0.85 : 0.85)
          : turn(event.key == "PageDown");
        return true;
      case "ArrowDown":
      case "ArrowUp":
        webtoon
          ? scrollWebtoon(event.key == "ArrowUp" ? -0.3 : 0.3)
          : turn(event.key == "ArrowDown");
        return true;
      case "ArrowLeft":
      case "ArrowRight":
        if (!webtoon) return false;
        turn(event.key == "ArrowRight");
        return true;
      case "Home":
      case "End":
        goToEnd(event.key == "End");
        return true;
      case "+":
      case "=":
      case "-":
        if (kind == "epub") return false;
        event.key == "-" ? readerScaleDown() : readerScaleUp();
        return true;
      case "f":
        toggleFullscreen();
        return true;
      case "m":
        toggleBars();
        return true;
      case "a":
        if (kind == "epub") reading.togglePanel();
        return true;
      case "p":
        if (kind == "pages") reading.togglePaper();
        return true;
      case "c":
        if (kind == "pages") extras.toggleCrop();
        return true;
      case "s":
        if (kind == "pages") extras.toggleShift();
        return true;
      case "Escape":
        if (kind == "epub" && extras.close()) return true;
        if (bookText.isOpen()) bookText.close();
        else if (document.fullscreenElement) document.exitFullscreen();
        else if (menuOpen()) toggleBars();
        else closeReader();
        return true;
    }
    return false;
  }

  function onKey(event) {
    if (!keyPressed(event)) return;
    event.preventDefault();
    event.stopImmediatePropagation();
  }
  window.addEventListener("keydown", onKey, true);

  // The mouse's back button
  function onMouseUp(event) {
    if (event.button != 3) return;
    event.preventDefault();
    reader() ? closeReader() : goBack();
  }
  window.addEventListener("mouseup", onMouseUp, true);

  //MBX Text EPUBs

  // The book is a document of its own: what happens over it is said there only
  const appPrepareFont = epubPrepareFont;
  epubPrepareFont = (contents) => {
    const ready = appPrepareFont(contents);
    const doc = contents.document;
    const style = doc.createElement("style");
    style.textContent =
      "body, body * { cursor: inherit } a, a * { cursor: pointer !important }";
    doc.head.append(style);
    frames.add(doc);
    doc.addEventListener(
      "mousemove",
      (event) => {
        const { x, y } = epubEventX(event);
        pointerMoved(x, y, null);
      },
      true,
    );
    doc.addEventListener("wheel", wheelMoved, {
      passive: false,
      capture: true,
    });
    doc.defaultView.addEventListener("keydown", onKey, true);
    doc.defaultView.addEventListener("mouseup", onMouseUp, true);
    return ready;
  };

  // Text being selected isn't a click on the page
  const appTap = epubHandleTap;
  epubHandleTap = (event) => {
    if (event.view?.getSelection?.()?.toString()) return;
    appTap(event);
  };

  const appBuildUI = epubBuildUI;
  let seekBar = null;
  epubBuildUI = () => {
    const ui = appBuildUI();
    if (seekBar) return ui;
    const fullscreen = document.createElement("button");
    fullscreen.className = "epub-btn";
    fullscreen.innerHTML =
      '<span class="ico icon-maximize reader-fullscreen"></span>';
    fullscreen.title = "Full screen (F)";
    fullscreen.addEventListener("click", toggleFullscreen);
    ui.root.querySelector("#epubTop").append(fullscreen);

    seekBar = document.createElement("input");
    seekBar.type = "range";
    seekBar.className = "epub-seek";
    seekBar.max = 1000;
    seekBar.addEventListener("change", () => {
      epubSeek(seekBar.value / 1000);
      seekBar.blur();
    });
    ui.progress.before(seekBar);
    ui.toc.addEventListener("change", () => ui.toc.blur());
    readerWatch.observe(ui.root, {
      attributes: true,
      attributeFilter: ["class", "data-theme"],
    });
    return ui;
  };

  function epubSeek(share) {
    const cfi = epub.book?.locations.cfiFromPercentage(share);
    if (!cfi || cfi == -1) return;
    epub.anchor = null;
    epub.rendition.display(cfi);
  }

  // Where you are: on the bar, and in the list of chapters
  const appUpdateProgress = epubUpdateProgress;
  epubUpdateProgress = (location) => {
    appUpdateProgress(location);
    const { locations, spine } = epub.book;
    seekBar.disabled = !locations.length();
    if (!seekBar.disabled)
      seekBar.value = Math.round(
        locations.percentageFromCfi(location.start.cfi) * 1000,
      );
    let chapter = null;
    let chapterIndex = -1;
    Array.from(epub.ui.toc.options).forEach((option) => {
      const index = option.value
        ? (spine.get(option.value.split("#")[0])?.index ?? -1)
        : -1;
      if (index > chapterIndex && index <= location.start.index) {
        chapter = option;
        chapterIndex = index;
      }
    });
    epub.ui.toc.value = chapter?.value ?? "";
  };

  //MBX What is always there

  const menuButton = document.createElement("span");
  menuButton.id = "readerMenuBtn";
  menuButton.className = "ico icon-menu glyph-dark";
  menuButton.title = "Reading bars (M)";
  menuButton.addEventListener("click", toggleBars);
  windowControls.prepend(menuButton);

  ["left", "right"].forEach((side) => {
    const arrow = document.createElement("div");
    arrow.className = `side-arrow side-arrow-${side}`;
    arrow.innerHTML = `<span class="ico icon-chevron-${side}"></span>`;
    body.append(arrow);
  });

  const fullscreenButton = document.createElement("span");
  fullscreenButton.id = "readerFullscreen";
  fullscreenButton.className =
    "reader-buttons press-button corner-left ico icon-maximize reader-fullscreen";
  fullscreenButton.title = "Full screen (F)";
  fullscreenButton.addEventListener("click", toggleFullscreen);
  readerCrop.before(fullscreenButton);
  readerTheme.classList.replace("corner-left", "pill-mid");
  topControls.classList.replace("buttons3", "buttons4");

  document.addEventListener("fullscreenchange", () => {
    document.querySelectorAll(".reader-fullscreen").forEach((icon) => {
      icon.classList.toggle("icon-minimize", !!document.fullscreenElement);
      icon.classList.toggle("icon-maximize", !document.fullscreenElement);
    });
  });

  // A book opens with its top bar for a moment: what there is, and where
  let shown = null;
  function readerChanged() {
    const kind = reader();
    body.classList.toggle("reading-epub", kind == "epub");
    if (kind == "epub") {
      dragbar.style.setProperty(
        "--reader-ink",
        getComputedStyle(epub.ui.root).color,
      );
    }
    if (kind == shown) return;
    shown = kind;
    body.classList.toggle("reading", !!kind);
    overBar = false;
    endPeek();
    if (!kind) {
      clearTimeout(idleTimer);
      delete body.dataset.side;
      if (document.fullscreenElement) document.exitFullscreen();
      return;
    }
    wake();
    if (kind == "pages" && !menuOpen()) {
      showPeek("top");
      endPeekSoon(INTRO);
    }
  }
  const readerWatch = new MutationObserver(readerChanged);
  readerWatch.observe(readerContainer, {
    attributes: true,
    attributeFilter: ["class"],
  });
})();
