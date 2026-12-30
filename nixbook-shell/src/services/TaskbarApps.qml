pragma Singleton

import qs.services
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Wayland

Singleton {
    id: root

    function isPinned(appId) {
        return Config.options.dock.pinnedApps.indexOf(appId) !== -1;
    }

    // dock.pinnedApps set in Nix (nixbookShellConfig): the pinned set is locked.
    readonly property bool pinsLocked: NixManaged.isPinned("dock.pinnedApps")

    function togglePin(appId) {
        if (root.pinsLocked) {
            Quickshell.execDetached(["notify-send", "-a", "Shell", Translation.tr("Dock pins are set in Nix"),
                Translation.tr("Edit dock.pinnedApps in your nixbookShellConfig settings to change them.")]);
            return;
        }
        if (root.isPinned(appId)) {
            const before = Array.from(Config.options.dock.pinnedApps)
            Config.options.dock.pinnedApps = before.filter(id => id !== appId)
            const name = DesktopEntries.heuristicLookup(appId)?.name ?? appId
            Undo.offer(Translation.tr("%1 removed from the dock").arg(name), () => {
                if (!root.isPinned(appId)) Config.options.dock.pinnedApps = before
            })
        } else {
            Config.options.dock.pinnedApps = Config.options.dock.pinnedApps.concat([appId])
        }
    }

    property list<var> apps: {
        var map = new Map();

        // Pinned apps
        const pinnedApps = Config.options?.dock.pinnedApps ?? [];
        for (const appId of pinnedApps) {
            if (!map.has(appId.toLowerCase())) map.set(appId.toLowerCase(), ({
                pinned: true,
                toplevels: []
            }));
        }

        // Separator
        if (pinnedApps.length > 0) {
            map.set("SEPARATOR", { pinned: false, toplevels: [] });
        }

        // Ignored apps
        const ignoredRegexStrings = Config.options?.dock.ignoredAppRegexes ?? [];
        const ignoredRegexes = ignoredRegexStrings.map(pattern => new RegExp(pattern, "i"));
        // Open windows
        for (const toplevel of ToplevelManager.toplevels.values) {
            if (ignoredRegexes.some(re => re.test(toplevel.appId))) continue;
            if (!map.has(toplevel.appId.toLowerCase())) map.set(toplevel.appId.toLowerCase(), ({
                pinned: false,
                toplevels: []
            }));
            map.get(toplevel.appId.toLowerCase()).toplevels.push(toplevel);
        }

        // One entry object per app, kept while the app is in the dock and
        // updated in place: new objects on every window open/close made every
        // dock button be destroyed and rebuilt (hover lost, launch hop cut).
        // `_entries` is a plain object mutated in place, so filling it from
        // this binding notifies nothing.
        var values = [];
        const kept = {};

        for (const [key, value] of map) {
            let entry = root._entries[key];
            if (!entry) {
                entry = appEntryComp.createObject(null, { appId: key, toplevels: value.toplevels, pinned: value.pinned });
            } else {
                entry.toplevels = value.toplevels;
                entry.pinned = value.pinned;
            }
            kept[key] = entry;
            values.push(entry);
        }
        for (const key in root._entries)
            if (!kept[key]) delete root._entries[key];
        for (const key in kept)
            root._entries[key] = kept[key];

        return values;
    }
    readonly property var _entries: ({})

    component TaskbarAppEntry: QtObject {
        id: wrapper
        required property string appId
        required property list<var> toplevels
        required property bool pinned
    }
    Component {
        id: appEntryComp
        TaskbarAppEntry {}
    }
}