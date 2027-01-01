pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

/**
 * The settings' built-in defaults (builtin-defaults.json, put in the shell's
 * tree by qml.nix): whether one was changed, and putting it back. Shown beside
 * each setting of the menu (NixManagedBadge.qml).
 */
Singleton {
    id: root
    property var defaults: ({})
    readonly property bool ready: Object.keys(root.defaults).length > 0

    // A leaf's default, undefined for none: a key it doesn't know, a group.
    function valueOf(key) {
        let o = root.defaults;
        for (const k of String(key).split(".")) {
            if (o === null || typeof o !== "object" || Array.isArray(o)) return undefined;
            o = o[k];
        }
        // (The file was made on someone's computer.)
        if (typeof o === "string") return o.replace(/^\/home\/[^\/]+/, Quickshell.env("HOME"));
        return o === null || (typeof o === "object" && !Array.isArray(o)) ? undefined : o;
    }
    function same(a, b) {
        // (A real read back isn't always what was written.)
        if (typeof a === "number" && typeof b === "number") return Math.abs(a - b) < 1e-4;
        return JSON.stringify(a) === JSON.stringify(b);
    }
    function changed(key) {
        if (!root.ready || !key || !Config.ready) return false;
        const builtin = root.valueOf(key);
        if (builtin === undefined) return false;
        const now = NixManaged.readPath(key);
        return now !== undefined && now !== null && !root.same(now, builtin);
    }
    // In words, for the tooltip.
    function text(key) {
        const v = root.valueOf(key);
        if (typeof v === "boolean") return v ? Translation.tr("On") : Translation.tr("Off");
        const s = Array.isArray(v) ? v.map(x => typeof x === "object" ? "…" : x).join(", ") : String(v ?? "");
        return s === "" ? Translation.tr("empty") : s.length > 60 ? s.slice(0, 59) + "…" : s;
    }
    // Back to it, with Undo.
    function reset(key, label) {
        if (!root.changed(key) || NixManaged.isPinned(key)) return;
        const before = JSON.parse(JSON.stringify(NixManaged.readPath(key)));
        NixManaged.writePath(key, root.valueOf(key));
        Undo.offer(label ? Translation.tr("%1: back to its default").arg(label) : Translation.tr("Back to its default"),
            () => NixManaged.writePath(key, before));
    }

    FileView {
        path: Quickshell.shellPath("builtin-defaults.json")
        printErrors: false
        onLoaded: {
            try {
                root.defaults = JSON.parse(text());
            } catch (e) {
                console.warn("[ConfigDefaults] unreadable:", e);
            }
        }
    }
}
