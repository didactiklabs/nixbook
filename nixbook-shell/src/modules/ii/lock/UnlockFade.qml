pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Wayland

/**
 * The lock screen's picture fading to the desktop on unlock (as Dux Shell
 * does), instead of a cut: it also covers the bar and the widgets while they
 * are built again. A window per screen, mapped under the lock screen while
 * it is locked (where niri never draws it, and never over an unlocked
 * desktop), taking no input; gone once faded.
 */
Scope {
    id: root

    property bool fading: false
    property real progress: 0

    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked) {
                fade.stop();
                root.fading = false;
                root.progress = 0;
            } else if (windows.instances.length > 0) {
                root.fading = true;
                fade.restart();
            }
        }
    }
    SequentialAnimation {
        id: fade
        // The first frames of the bar being built go by under the picture.
        PauseAnimation { duration: 80 }
        NumberAnimation {
            target: root
            property: "progress"
            from: 0
            to: 1
            duration: 420
            easing.type: Easing.InOutCubic
        }
        ScriptAction { script: root.fading = false }
    }

    Variants {
        id: windows
        model: GlobalStates.screenLocked || root.fading ? Quickshell.screens : []

        PanelWindow {
            id: cover
            required property var modelData
            screen: cover.modelData
            color: "transparent"
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:unlockFade"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}
            // One picture: no depth and stencil buffers.
            surfaceFormat.depthStencil: false

            Image {
                anchors.fill: parent
                // As the lock surface shows it (LockSurface.qml), decoded once.
                source: {
                    const p = Wallpapers.posterFor(Config.options.background.lockWall !== ""
                        ? Config.options.background.lockWall
                        : Config.options.background.wallpaperPath);
                    return p ? `file://${p}` : "";
                }
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                sourceSize: width > 0 && height > 0
                    ? Wallpapers.pixelSize(cover.screen.name, width, height, cover.screen.devicePixelRatio)
                    : Qt.size(1, 1)
                opacity: 1 - root.progress
                scale: 1 + 0.04 * root.progress
            }
        }
    }
}
