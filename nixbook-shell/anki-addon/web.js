// nixbook-shell's script in every Anki web page (theme.py puts it in Anki's
// web profiles, before the page's own code; window.__nixbookAnkiCss is set
// just before it).
//  1. The shell's colours: a <style> with Anki's CSS variables (--fg,
//     --canvas…), replaced live by window.__nixbookAnkiSetCss(css); "" takes
//     it away (Anki's own colours).
//  2. Cards readable in dark mode: text pasted from a light page keeps its
//     inline light background and dark colours. In the card (#qa), while
//     the page is dark: a light inline background is made dark (same hue),
//     then text that doesn't stand out from what is behind it gets the
//     nearest lightness that does (4.5:1). Put back as it was in light mode.
(function () {
  "use strict";
  // Already here (the page was sent the script again): only the colours.
  if (window.__nixbookAnkiSetCss) {
    window.__nixbookAnkiSetCss(window.__nixbookAnkiCss);
    return;
  }

  let style = null;
  function putStyle(css) {
    if (!css) {
      if (style) style.remove();
      style = null;
      return;
    }
    if (!style) {
      style = document.createElement("style");
      style.id = "nixbook-shell-colors";
    }
    style.textContent = css;
    // Last in <head>, after Anki's own sheets (the rules are !important
    // anyway).
    const parent = document.head || document.documentElement;
    if (parent && (style.parentNode !== parent || style.nextSibling))
      parent.appendChild(style);
  }

  // Colours ---------------------------------------------------------------

  function parse(color) {
    const m =
      /rgba?\(\s*([\d.]+)[,\s]+([\d.]+)[,\s]+([\d.]+)(?:[,\s/]+([\d.]+%?))?\s*\)/.exec(
        color || "",
      );
    if (!m) return null;
    let a = m[4] === undefined ? 1 : parseFloat(m[4]);
    if (m[4] && m[4].endsWith("%")) a /= 100;
    return [+m[1], +m[2], +m[3], a];
  }
  function luminance(c) {
    const lin = (v) => {
      v /= 255;
      return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
    };
    return 0.2126 * lin(c[0]) + 0.7152 * lin(c[1]) + 0.0722 * lin(c[2]);
  }
  function contrast(a, b) {
    const la = luminance(a),
      lb = luminance(b);
    return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
  }
  function toHsl(c) {
    const r = c[0] / 255,
      g = c[1] / 255,
      b = c[2] / 255;
    const max = Math.max(r, g, b),
      min = Math.min(r, g, b);
    const l = (max + min) / 2;
    if (max === min) return [0, 0, l];
    const d = max - min;
    const s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
    let h;
    if (max === r) h = (g - b) / d + (g < b ? 6 : 0);
    else if (max === g) h = (b - r) / d + 2;
    else h = (r - g) / d + 4;
    return [h / 6, s, l];
  }
  function fromHsl(h, s, l) {
    if (s === 0) return [l * 255, l * 255, l * 255];
    const q = l < 0.5 ? l * (1 + s) : l + s - l * s,
      p = 2 * l - q;
    const f = (t) => {
      if (t < 0) t += 1;
      if (t > 1) t -= 1;
      if (t < 1 / 6) return p + (q - p) * 6 * t;
      if (t < 1 / 2) return q;
      if (t < 2 / 3) return p + (q - p) * (2 / 3 - t) * 6;
      return p;
    };
    return [f(h + 1 / 3) * 255, f(h) * 255, f(h - 1 / 3) * 255];
  }
  function css(c) {
    return `rgb(${Math.round(c[0])}, ${Math.round(c[1])}, ${Math.round(c[2])})`;
  }
  // The lightest of a colour's lightnesses closest to it with RATIO against
  // BG (towards light: the page is dark).
  function readableOn(color, bg, ratio) {
    const [h, s, l] = toHsl(color);
    for (let step = 1; step <= 100; step++) {
      for (const shift of [step / 100, -step / 100]) {
        const nl = l + shift;
        if (nl < 0 || nl > 1) continue;
        const c = fromHsl(h, s, nl);
        if (contrast(c, bg) >= ratio) return c;
      }
    }
    return luminance(bg) > 0.18 ? [0, 0, 0] : [255, 255, 255];
  }

  // Dark mode readability ------------------------------------------------

  const SKIP = new Set([
    "IMG",
    "SVG",
    "VIDEO",
    "CANVAS",
    "PICTURE",
    "IFRAME",
    "AUDIO",
    "SOURCE",
    "MATH",
    "STYLE",
    "SCRIPT",
    "BR",
    "HR",
  ]);
  const FIXED = "data-nixbook-fixed";

  function isDark() {
    const d = document.documentElement,
      b = document.body;
    return !!(
      (d && d.classList.contains("night-mode")) ||
      (b &&
        (b.classList.contains("nightMode") ||
          b.classList.contains("night_mode")))
    );
  }
  function canvas() {
    const own = parse(getComputedStyle(document.body).backgroundColor);
    return own && own[3] > 0.5 ? own : [44, 44, 44, 1];
  }
  function behind(el, root, base) {
    for (let e = el; e; e = e.parentElement) {
      const c = parse(getComputedStyle(e).backgroundColor);
      if (c && c[3] > 0.5) return c;
      if (e === root) break;
    }
    return base;
  }
  function remember(el, prop) {
    const key = `nixbook${prop === "color" ? "Fg" : "Bg"}`;
    if (el.dataset[key] === undefined) {
      el.dataset[key] =
        `${el.style.getPropertyValue(prop)}|${el.style.getPropertyPriority(prop)}`;
    }
    el.setAttribute(FIXED, "");
  }
  function restore(root) {
    for (const el of root.querySelectorAll(`[${FIXED}]`)) {
      for (const [key, prop] of [
        ["nixbookFg", "color"],
        ["nixbookBg", "background-color"],
      ]) {
        const saved = el.dataset[key];
        if (saved === undefined) continue;
        const [value, priority] = saved.split("|");
        if (value) el.style.setProperty(prop, value, priority);
        else el.style.removeProperty(prop);
        delete el.dataset[key];
      }
      el.removeAttribute(FIXED);
    }
  }
  function hasText(el) {
    for (const n of el.childNodes) {
      if (n.nodeType === 3 && n.nodeValue.trim()) return true;
    }
    return false;
  }

  let fixing = false;
  function fix() {
    const root = document.getElementById("qa");
    if (!root || !document.body) return;
    fixing = true;
    try {
      restore(root);
      if (!isDark()) return;
      const els = Array.prototype.slice
        .call(root.querySelectorAll("*"), 0, 5000)
        .filter(
          (el) =>
            !SKIP.has(el.tagName.toUpperCase()) && !el.closest("svg, math"),
        );
      // Light backgrounds the text brought along (inline, or a table's
      // bgcolor): dark, same hue.
      for (const el of els) {
        if (!el.style.backgroundColor && !el.hasAttribute("bgcolor")) continue;
        const bg = parse(getComputedStyle(el).backgroundColor);
        if (!bg || bg[3] < 0.5 || luminance(bg) < 0.25) continue;
        const [h, s, l] = toHsl(bg);
        remember(el, "background-color");
        el.style.setProperty(
          "background-color",
          css(
            fromHsl(h, Math.min(s, 0.5), Math.max(0.1, Math.min(0.2, 1 - l))),
          ),
          "important",
        );
      }
      // Then text that doesn't stand out from what is behind it.
      const base = canvas();
      for (const el of els) {
        if (!hasText(el)) continue;
        const fg = parse(getComputedStyle(el).color);
        if (!fg || fg[3] < 0.3) continue;
        const bg = behind(el, root, base);
        if (contrast(fg, bg) >= 4.5) continue;
        remember(el, "color");
        el.style.setProperty(
          "color",
          css(readableOn(fg, bg, 4.5)),
          "important",
        );
      }
    } finally {
      // The observers' records of our own changes come after this.
      setTimeout(() => {
        fixing = false;
      }, 0);
    }
  }

  let pending = false;
  function later() {
    if (pending || fixing) return;
    pending = true;
    setTimeout(() => {
      pending = false;
      fix();
    }, 0);
  }

  let watchingCard = null;
  const cardObserver = new MutationObserver(later);
  function watchCard() {
    const root = document.getElementById("qa");
    if (!root || root === watchingCard) return;
    cardObserver.disconnect();
    cardObserver.observe(root, {
      childList: true,
      subtree: true,
      characterData: true,
    });
    watchingCard = root;
    later();
  }

  function start() {
    putStyle(window.__nixbookAnkiCss);
    watchCard();
    // Light/dark switched: Anki flips these classes in place.
    const themeObserver = new MutationObserver(later);
    themeObserver.observe(document.documentElement, {
      attributes: true,
      attributeFilter: ["class"],
    });
    if (document.body)
      themeObserver.observe(document.body, {
        attributes: true,
        attributeFilter: ["class"],
      });
    // #qa added later (the reviewer builds its page in steps).
    new MutationObserver(watchCard).observe(
      document.body || document.documentElement,
      { childList: true },
    );
  }

  window.__nixbookAnkiSetCss = function (text) {
    window.__nixbookAnkiCss = text;
    putStyle(text);
    later();
  };
  window.__nixbookAnkiFix = fix; // tests

  putStyle(window.__nixbookAnkiCss);
  if (document.readyState === "loading")
    document.addEventListener("DOMContentLoaded", start);
  else start();
})();
