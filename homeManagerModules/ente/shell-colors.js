// Ente Photos in the shell's colours: loaded in the app's main process before
// it (Electron's -r, desktopApps.nix), this puts the stylesheet nixbook-shell
// renders (app-templates/ente.css) in Ente's own pages, and again when it
// changes. Not the shell's Electron bridge, which would also let the desktop
// agents read the pages: these are end-to-end encrypted photos. Nothing here
// reads a page. Without the file, Ente's own colours.
"use strict";
const { app, nativeTheme, webContents } = require("electron");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");

const folder = path.join(
  process.env.XDG_STATE_HOME || path.join(os.homedir(), ".local/state"),
  "quickshell/user/generated/apps",
);
const name = "ente.css";
// Page → the key of the style it has now.
const styled = new Map();

// Colours only: nothing that would have the page fetch something (a style
// sheet can send what a page shows, a character at a time).
const harmless = (css) =>
  !/url\s*\(|image-set|@import|@font-face|\\/i.test(css);

const read = () => {
  try {
    const css = fs.readFileSync(path.join(folder, name), "utf8");
    return harmless(css) ? css : "";
  } catch {
    return "";
  }
};

// Some of Ente's dialogs have a light and a dark look of their own, no colour
// variable: Ente picks it from the system's, which here is the palette's.
const follow = () => {
  const mode = /color-scheme:\s*(dark|light)\b/.exec(read())?.[1] ?? "system";
  if (nativeTheme.themeSource !== mode) nativeTheme.themeSource = mode;
};
void app.whenReady().then(follow);

// One at a time for a page: two at once would lose a key, and its style stay.
const turns = new Map();
const style = (page, fresh) => {
  const turn = (turns.get(page.id) ?? Promise.resolve()).then(() =>
    restyle(page, fresh),
  );
  turns.set(page.id, turn);
  return turn;
};
const restyle = async (page, fresh) => {
  if (page.isDestroyed() || !page.getURL().startsWith("ente://")) return;
  const css = read();
  const old = fresh ? undefined : styled.get(page.id);
  styled.delete(page.id);
  try {
    // The new one first: no moment without either. Not as the user's own
    // style (cssOrigin): Electron doesn't take those back.
    if (css) styled.set(page.id, await page.insertCSS(css));
    if (old) await page.removeInsertedCSS(old);
  } catch {
    // The page went meanwhile.
  }
};

app.on("web-contents-created", (_event, page) => {
  const id = page.id;
  // A loaded page has none of the former one's.
  page.on("dom-ready", () => void style(page, true));
  page.on("destroyed", () => {
    styled.delete(id);
    turns.delete(id);
  });
});

// The folder: the file is replaced by rename, or not there yet.
let timer;
try {
  fs.mkdirSync(folder, { recursive: true });
  fs.watch(folder, (_event, file) => {
    if (file && file !== name) return;
    clearTimeout(timer);
    timer = setTimeout(() => {
      if (app.isReady()) follow();
      webContents.getAllWebContents().forEach((p) => void style(p, false));
    }, 100);
  }).on("error", () => {});
} catch {
  // Coloured at each start only.
}
