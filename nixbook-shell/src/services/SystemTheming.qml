pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.functions

/**
 * The cursor themes installed, and applying one (Settings > Niri > Cursor;
 * scripts/theming/set-cursor-theme.sh).
 */
Singleton {
    id: root

    property list<string> cursorThemes: []

    // Writes every cursor sink: gsettings + ~/.icons/default + niri (qssettings/shell.kdl)
    function applyCursorTheme(theme, size) {
        NiriConfig.options.cursor.theme = theme
        NiriConfig.options.cursor.size = size
        if (theme !== "")
            Quickshell.execDetached(["bash", FileUtils.trimFileProtocol(`${Directories.scriptPath}/theming/set-cursor-theme.sh`), theme, String(size)])
    }

    Process {
        running: true
        // The system's and the user's profiles, and what is dropped in the home.
        command: ["bash", "-c", `
            find -L /run/current-system/sw/share/icons "/etc/profiles/per-user/$USER/share/icons" "$HOME/.nix-profile/share/icons" \
                /usr/share/icons "$HOME/.local/share/icons" "$HOME/.icons" \
                -mindepth 2 -maxdepth 2 -type d -name cursors -printf '%P\\n' 2>/dev/null | sed 's|/cursors$||' | grep -vx default | sort -u
        `]
        stdout: StdioCollector {
            onStreamFinished: root.cursorThemes = text.split("\n").filter(l => l !== "")
        }
    }
}
