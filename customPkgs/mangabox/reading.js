// nixbook: the shell's colours, and what makes a long read comfortable: for text EPUBs
// real book fonts, line lengths and spacing, and one panel for it all; for pages, the
// scans as they are. Loaded before script-desktop.js; wraps the app's own functions.

const reading = (() => {
  const root = document.documentElement;
  const stored = (key, fallback) =>
    localStorage.getItem(`mb00${key}`) ?? fallback;

  //MBX The shell's colours

  // On unless another theme is picked with the app's theme button. Kept here, not with
  // the app's theme: that one is on the Komga server, for the phone too
  let shell = window.shellColors?.get() ?? null;
  const shellOn = () => !!shell && stored("ShellColors", "1") == "1";

  const shellStyle = document.createElement("style");
  document.head.append(shellStyle);

  function shellCss({ mode, colors: c }) {
    const fade = (color, share) =>
      `color-mix(in srgb, ${color} ${share}%, transparent)`;
    const vars = {
      "--mb-accent": c.primary,
      "--mb-accent-light": c.primary,
      "--mb-accent-dark": c.primary,
      "--mb-accent-active": c.primary_container,
      "--mb-accent-a30": fade(c.primary, 30),
      "--mb-accent-a50": fade(c.primary, 50),
      "--mb-red-hover": fade(c.primary, 50),
      "--on-accent": c.on_primary,
      "--mb-login-gradient": `linear-gradient(135deg, color-mix(in srgb, ${c.primary} ${mode == "dark" ? 12 : 45}%, black), color-mix(in srgb, ${c.primary} ${mode == "dark" ? 3 : 20}%, black))`,
      "--mb-page-color": c.surface,
      "--mb-card-color": c.surface_container,
      "--mb-card-color-alpha": `${c.surface_container}65`,
      "--mb-modal-border": c.outline_variant,
      "--mb-placeholder-color": c.surface_container_low,
      "--mb-gear-color": c.surface_container_low,
      "--mb-input-color": c.surface,
      "--mb-hover-color": c.surface_container_highest,
      "--mb-active-color": c.surface_container_highest,
      "--mb-login-border-color": c.outline_variant,
      "--mb-login-button-color": c.surface_container_highest,
      "--mb-text-color": c.on_surface,
      "--mb-text-color-hi": c.on_surface,
      "--mb-glyph-color": c.on_surface_variant,
      "--mb-patch-color": c.on_surface_variant,
      "--mb-bar-color": c.outline_variant,
      "--paper": c.surface,
      "--ink": c.on_surface,
    };
    const lines = Object.entries(vars)
      .filter(([, value]) => value && !value.includes("undefined"))
      .map(([name, value]) => `${name}: ${value} !important;`);
    return `:root[data-shell] { ${lines.join(" ")} }
			:root[data-shell][data-theme-reader="classic"] {
				--mb-gr-color-1: ${c.surface_container} !important;
				--mb-gr-color-2: ${c.surface_container_lowest} !important;
			}`;
  }

  function applyShell() {
    shellStyle.textContent = shell ? shellCss(shell) : "";
    root.toggleAttribute("data-shell", shellOn());
    // Hidden by the app's own style otherwise: the accent is the shell's
    colorChanger.style.display = shellOn() ? "none" : "";
    if (shellOn()) {
      root.setAttribute("data-theme", shell.mode);
      mb.darkTheme = shell.mode == "dark";
      mb.themeControl.forEach((item) => themeLabel.classList.remove(item.icon));
      themeChanger.title = "The desktop's colours";
    }
    themeLabel.classList.toggle("icon-monitor", shellOn());
    if (!epub.ui) return;
    epubApplyTheme();
    epub.rendition?.getContents().forEach(dress);
  }

  ["changeTheme", "changeLogoTheme"].forEach((name) => {
    const own = window[name];
    window[name] = (...args) => {
      own(...args);
      applyShell();
    };
  });

  // The theme button: the desktop's colours, then light, dark and the system's
  themeChanger.addEventListener(
    "click",
    (event) => {
      if (!shell || (!shellOn() && mb.themePrefs != mb.themeControl.length - 1))
        return;
      event.stopImmediatePropagation();
      localStorage.setItem("mb00ShellColors", shellOn() ? "0" : "1");
      if (!shellOn()) mb.themePrefs = 0;
      changeTheme();
    },
    true,
  );

  window.shellColors?.onChange((colors) => {
    shell = colors;
    if (shell) applyShell();
    else
      isLogoScreenHidden()
        ? changeTheme()
        : changeLogoTheme(mbPrefersDarkMode.matches);
  });

  //MBX Text EPUBs: the text

  const FONTS = {
    serif: "'Literata', 'Noto Serif CJK JP', serif",
    sans: "'Atkinson Hyperlegible Next', 'Noto Sans CJK JP', sans-serif",
  };
  const SPACINGS = [null, 1.2, 1.35, 1.5, 1.65, 1.8, 2, 2.3];
  const FONT_SIZE = 120; // 19 px: 16, a browser's, is small for a book at a laptop's distance
  const LINE = 36; // em, about 70 characters: longer lines are harder to follow

  const faces = [
    ["Literata", "Literata", "ttf"],
    ["Atkinson Hyperlegible Next", "AtkinsonHyperlegibleNext", "otf"],
  ]
    .flatMap(([family, file, type]) =>
      [
        ["Regular", 400, "normal"],
        ["Italic", 400, "italic"],
        ["Bold", 700, "normal"],
        ["BoldItalic", 700, "italic"],
      ].map(
        ([cut, weight, style]) =>
          `@font-face { font-family: '${family}'; font-weight: ${weight}; font-style: ${style}; src: url('${new URL(`reading-fonts/${file}-${cut}.${type}`, document.baseURI)}'); }`,
      ),
    )
    .join("\n");

  // Before the book's own style, which wins: a book that says nothing isn't left with
  // the browser's look
  const BASE = `${faces}
		html { font-family: ${FONTS.serif}; line-height: 1.5; font-kerning: normal; text-rendering: optimizeLegibility }`;

  // After it: what was chosen in the panel
  const CHOSEN = `
		html[data-font] body, html[data-font] body *:not(pre, pre *, code, kbd, samp, svg *) { font-family: var(--chosen-font) !important }
		html[data-spacing] body, html[data-spacing] body :is(p, li, dd, div, blockquote) { line-height: var(--chosen-spacing) !important }
		html[data-left] body :is(p, li, dd, blockquote) { text-align: start !important }
		html[data-dyed] body *:not(a, a *, svg *) { color: inherit !important; background-color: transparent !important }
		html[data-dyed] a, html[data-dyed] a * { background-color: transparent !important }
		::selection { background: var(--accent, #b4d5fe); color: var(--on-accent, #000000) }`;

  const ownPref = epubPref;
  epubPref = (key, fallback) => {
    if (key == "FontSize") fallback = FONT_SIZE;
    if (key == "Theme") {
      const theme = ownPref(key, shellOn() ? "shell" : "light");
      return theme == "shell" && !shellOn() ? "light" : theme;
    }
    return ownPref(key, fallback);
  };

  EPUB_THEMES.shell = {
    body: {
      color: "var(--ink) !important",
      background: "var(--paper) !important",
    },
    a: { color: "var(--accent) !important" },
  };

  const spacing = () => {
    const value = Number(epubPref("Spacing", 0));
    return SPACINGS.includes(value) ? value : null;
  };

  // A book's page (its own document) takes what was chosen
  function dress(contents) {
    const html = contents.document.documentElement;
    const set = (name, attribute, value) => {
      html.toggleAttribute(attribute, !!value);
      value
        ? html.style.setProperty(name, value)
        : html.style.removeProperty(name);
    };
    set("--chosen-font", "data-font", FONTS[epubPref("Font", "book")]);
    set("--chosen-spacing", "data-spacing", spacing());
    html.toggleAttribute("data-left", epubPref("Align", "book") == "left");
    html.toggleAttribute("data-dyed", epubPref("Theme") != "light");
    const colors = shellOn() ? shell.colors : {};
    Object.entries({
      "--ink": colors.on_surface,
      "--paper": colors.surface,
      "--accent": colors.primary,
      "--on-accent": colors.on_primary,
    }).forEach(([name, value]) =>
      value
        ? html.style.setProperty(name, value)
        : html.style.removeProperty(name),
    );
  }

  const ownApplyFont = epubApplyFont;
  epubApplyFont = (contents) => {
    ownApplyFont(contents);
    dress(contents);
  };

  const ownPrepareFont = epubPrepareFont;
  epubPrepareFont = (contents) => {
    const doc = contents.document;
    const add = (css, where) => {
      const style = doc.createElement("style");
      style.textContent = css;
      doc.head[where](style);
    };
    ownPrepareFont(contents);
    add(BASE, "prepend");
    add(CHOSEN, "append");
    // The fonts first: pages laid out with another one would be cut elsewhere
    const family =
      epubPref("Font", "book") == "sans"
        ? "Atkinson Hyperlegible Next"
        : "Literata";
    const loaded = ["", "bold ", "italic "].map((cut) =>
      doc.fonts.load(`${cut}16px '${family}'`),
    );
    return Promise.race([
      Promise.allSettled(loaded),
      new Promise((done) => setTimeout(done, 1500)),
    ]);
  };

  // The margins leave lines of a readable length, whatever the window's width
  epubGap = () => {
    const width = epub.ui.viewer.clientWidth;
    const columns = width >= 900 ? 2 : 1;
    const line = (LINE * 16 * Number(epubPref("FontSize"))) / 100;
    const gap = Math.max(width / 12, width / columns - line) * epubMargin();
    return Math.max(16, Math.round(gap / 2) * 2);
  };

  const ownApplyTheme = epubApplyTheme;
  epubApplyTheme = () => {
    const theme = epubPref("Theme");
    epub.ui.root.dataset.theme = theme;
    epub.rendition?.themes.select(theme);
    epub.rendition?.getContents().forEach(dress);
    refreshPanel();
  };

  //MBX Text EPUBs: the panel

  let panel = null;

  function stepper(name, label, step) {
    return `<div class="type-row"><span>${label}</span><div class="type-group">
			<button class="epub-btn" data-step="${name}:-1" aria-label="${label} −">−</button>
			<output data-value="${name}"></output>
			<button class="epub-btn" data-step="${name}:1" aria-label="${label} +">+</button></div></div>`;
  }

  function choices(name, label, options) {
    const buttons = Object.entries(options)
      .map(
        ([value, text]) =>
          `<button class="epub-btn" data-choice="${name}:${value}">${text}</button>`,
      )
      .join("");
    return `<div class="type-row"><span>${label}</span><div class="type-group">${buttons}</div></div>`;
  }

  function refreshPanel() {
    if (!panel) return;
    const values = {
      size: `${epubPref("FontSize")}%`,
      margin: `${Math.round(epubMargin() * 100)}%`,
      spacing: spacing() ?? "Book",
    };
    panel
      .querySelectorAll("[data-value]")
      .forEach((output) => (output.textContent = values[output.dataset.value]));
    const chosen = {
      Font: epubPref("Font", "book"),
      Align: epubPref("Align", "book"),
      Theme: epubPref("Theme"),
      TimeLeft: epubPref("TimeLeft", "on"),
    };
    panel.querySelectorAll("[data-choice]").forEach((button) => {
      const [name, value] = button.dataset.choice.split(":");
      button.classList.toggle("chosen", chosen[name] == value);
    });
    panel.querySelector('[data-choice="Theme:shell"]').hidden = !shellOn();
  }

  const steps = {
    size: (by) => epubChangeFont(by * 10),
    margin: (by) => epubChangeMargin(by),
    spacing: (by) => {
      const index = Math.min(
        SPACINGS.length - 1,
        Math.max(0, SPACINGS.indexOf(spacing()) + by),
      );
      epubSetPref("Spacing", SPACINGS[index] ?? 0);
      epubRelayout();
    },
  };

  function buildPanel(ui) {
    panel = document.createElement("div");
    panel.className = "epub-type";
    panel.hidden = true;
    panel.innerHTML =
      stepper("size", "Text size") +
      stepper("spacing", "Line spacing") +
      stepper("margin", "Margins") +
      choices("Font", "Font", { book: "Book", serif: "Serif", sans: "Sans" }) +
      choices("Align", "Alignment", { book: "Book", left: "Left" }) +
      choices("Theme", "Colours", {
        shell: "Desktop",
        light: "White",
        sepia: "Sepia",
        dark: "Dark",
      }) +
      choices("TimeLeft", "Time left", { on: "Shown", off: "Hidden" }) +
      '<button class="epub-btn type-reset">Back to the defaults</button>';
    panel.addEventListener("click", (event) => {
      const button = event.target.closest("button");
      if (!button) return;
      if (button.dataset.step) {
        const [name, by] = button.dataset.step.split(":");
        steps[name](Number(by));
      } else if (button.dataset.choice) {
        const [name, value] = button.dataset.choice.split(":");
        epubSetPref(name, value);
        bookText.applyFoot();
        name == "Theme" ? epubApplyTheme() : epubRelayout();
      } else {
        [
          "FontSize",
          "Margin",
          "Spacing",
          "Font",
          "Align",
          "Theme",
          "TimeLeft",
        ].forEach((key) => localStorage.removeItem(`mb00Epub${key}`));
        bookText.applyFoot();
        epubApplyTheme();
        epubRelayout();
      }
      refreshPanel();
    });
    ui.root.append(panel);

    const open = document.createElement("button");
    open.className = "epub-btn epub-type-open";
    open.innerHTML = '<span class="ico icon-a-large-small"></span>';
    open.title = "Text, margins and colours (A)";
    open.addEventListener("click", togglePanel);
    ui.root.querySelector("#epubFontDown").before(open);
  }

  function togglePanel() {
    const show = panel.hidden;
    if (show) epubShowBars(true);
    panel.hidden = !show;
    refreshPanel();
  }

  const ownBuildUI = epubBuildUI;
  epubBuildUI = () => {
    const ui = ownBuildUI();
    if (!panel) buildPanel(ui);
    return ui;
  };

  const ownShowBars = epubShowBars;
  epubShowBars = (show) => {
    ownShowBars(show);
    if (!show && panel) panel.hidden = true;
  };

  // The size changed by a key or the wheel: said on the panel too
  const ownRelayout = epubRelayout;
  epubRelayout = () => {
    ownRelayout();
    refreshPanel();
  };

  //MBX Pages

  // The app ages every page: a yellowed tint, paper grain, a shaded spine. Off, a scan
  // has its own white and a picture over two pages no seam
  const paperButton = document.createElement("span");
  paperButton.id = "readerPaper";
  paperButton.className =
    "reader-buttons press-button pill-mid ico icon-book-open";
  readerTheme.before(paperButton);
  function applyPaper() {
    const paper = stored("Paper", "0") == "1";
    document.body.classList.toggle("clean-pages", !paper);
    paperButton.classList.toggle("off", !paper);
    paperButton.title = `Paper look: ${paper ? "on" : "off"} (P)`;
  }
  function togglePaper() {
    localStorage.setItem("mb00Paper", stored("Paper", "0") == "1" ? "0" : "1");
    applyPaper();
  }
  paperButton.addEventListener("click", togglePaper);

  applyPaper();
  applyShell();
  return { togglePanel, togglePaper };
})();
