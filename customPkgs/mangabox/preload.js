// nixbook: the desktop shell's colours, which nixbook-shell renders for this app
// (Settings > Appearance > Color generation > Apps) and renders again when they change.
// No file: null, the app's own colours.
(() => {
  const fsSync = require("fs");
  const path = require("path");
  const os = require("os");
  const state =
    process.env.XDG_STATE_HOME || path.join(os.homedir(), ".local/state");
  const folder = path.join(state, "quickshell/user/generated/apps");
  const read = () => {
    try {
      const { mode, colors } = JSON.parse(
        fsSync.readFileSync(path.join(folder, "mangabox.json"), "utf8"),
      );
      const valid = Object.entries(colors).filter(([, color]) =>
        /^#[0-9a-f]{6}$/i.test(color),
      );
      return {
        mode: mode == "light" ? "light" : "dark",
        colors: Object.fromEntries(valid),
      };
    } catch {
      return null;
    }
  };
  contextBridge.exposeInMainWorld("shellColors", {
    get: read,
    onChange: (callback) => {
      let timer = null;
      try {
        fsSync.watch(folder, (_, name) => {
          if (name && !name.includes("mangabox")) return;
          clearTimeout(timer);
          timer = setTimeout(() => callback(read()), 100);
        });
      } catch {} // no nixbook-shell here
    },
  });
})();
